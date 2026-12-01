import SwiftUI
import SimpleBlogKit

#if os(iOS)
import UIKit
#endif

// MARK: - Markdown 编辑器（带光标 / 选区控制）

#if os(iOS)
final class MarkdownEditorController: ObservableObject {
    weak var textView: UITextView?

    var currentText: String { textView?.text ?? "" }
    var selectedText: String {
        guard let textView else { return "" }
        let ns = (textView.text ?? "") as NSString
        return ns.substring(with: textView.selectedRange)
    }

    /// 用前缀 / 后缀包裹选区；没有选区时插入占位文字。
    func wrap(_ prefix: String, _ suffix: String = "", placeholder: String = "") {
        guard let textView else { return }
        let text = textView.text ?? ""
        let range = textView.selectedRange
        let ns = text as NSString
        let selected = ns.substring(with: range)
        let inner = selected.isEmpty ? placeholder : selected
        let replacement = prefix + inner + suffix
        textView.text = ns.replacingCharacters(in: range, with: replacement)
        let start = range.location + (prefix as NSString).length
        textView.selectedRange = NSRange(location: start, length: (inner as NSString).length)
        notifyChange()
    }

    /// 在选中行（或光标所在行）的行首插入标记。
    func prefixLine(_ marker: String) {
        prefixLines(marker)
    }

    func prefixLines(_ marker: String) {
        guard let textView else { return }
        let ns = (textView.text ?? "") as NSString
        let sel = textView.selectedRange
        var lineStart = min(sel.location, ns.length)
        while lineStart > 0 && ns.character(at: lineStart - 1) != 10 { lineStart -= 1 }
        var lineEnd = min(sel.location + sel.length, ns.length)
        while lineEnd < ns.length && ns.character(at: lineEnd) != 10 { lineEnd += 1 }
        let range = NSRange(location: lineStart, length: lineEnd - lineStart)
        let block = ns.substring(with: range)
        let newBlock = block
            .components(separatedBy: "\n")
            .map { marker + $0 }
            .joined(separator: "\n")
        textView.text = ns.replacingCharacters(in: range, with: newBlock)
        textView.selectedRange = NSRange(location: lineStart, length: (newBlock as NSString).length)
        notifyChange()
    }

    func insert(_ text: String) {
        insertBlock(text)
    }

    /// 用新文本替换选区，光标落在末尾。
    func insertBlock(_ block: String) {
        guard let textView else { return }
        let ns = (textView.text ?? "") as NSString
        let range = textView.selectedRange
        textView.text = ns.replacingCharacters(in: range, with: block)
        textView.selectedRange = NSRange(location: range.location + (block as NSString).length, length: 0)
        notifyChange()
    }

    func uppercaseSelection(placeholder: String = "大写文字") {
        guard let textView else { return }
        let ns = (textView.text ?? "") as NSString
        let range = textView.selectedRange
        let selected = ns.substring(with: range)
        let inner = (selected.isEmpty ? placeholder : selected).uppercased()
        textView.text = ns.replacingCharacters(in: range, with: inner)
        textView.selectedRange = NSRange(location: range.location, length: (inner as NSString).length)
        notifyChange()
    }

    func replaceAll(_ newText: String) {
        guard let textView else { return }
        textView.text = newText
        let end = (newText as NSString).length
        textView.selectedRange = NSRange(location: end, length: 0)
        notifyChange()
    }

    func focus() {
        textView?.becomeFirstResponder()
    }

    func resign() {
        textView?.resignFirstResponder()
    }

    private func notifyChange() {
        guard let textView else { return }
        textView.delegate?.textViewDidChange?(textView)
        textView.becomeFirstResponder()
    }
}

struct MarkdownEditor: UIViewRepresentable {
    @Binding var text: String
    let controller: MarkdownEditorController

    func makeUIView(context: Context) -> UITextView {
        let textView = UITextView()
        textView.font = .systemFont(ofSize: 16)
        textView.textColor = .label
        textView.backgroundColor = .clear
        textView.textContainerInset = UIEdgeInsets(top: 10, left: 14, bottom: 24, right: 14)
        textView.autocorrectionType = .no
        textView.autocapitalizationType = .none
        textView.smartQuotesType = .no
        textView.smartDashesType = .no
        textView.keyboardDismissMode = .interactive
        textView.delegate = context.coordinator
        textView.text = text
        controller.textView = textView
        return textView
    }

    func updateUIView(_ textView: UITextView, context: Context) {
        if textView.text != text {
            let selected = textView.selectedRange
            textView.text = text
            textView.selectedRange = NSRange(location: min(selected.location, (text as NSString).length), length: 0)
        }
        controller.textView = textView
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(text: $text)
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var text: Binding<String>

        init(text: Binding<String>) {
            self.text = text
        }

        func textViewDidChange(_ textView: UITextView) {
            text.wrappedValue = textView.text
        }
    }
}
#else
final class MarkdownEditorController: ObservableObject {
    var currentText: String { "" }
    var selectedText: String { "" }
    func wrap(_ prefix: String, _ suffix: String = "", placeholder: String = "") {}
    func prefixLine(_ marker: String) {}
    func prefixLines(_ marker: String) {}
    func insert(_ text: String) {}
    func insertBlock(_ block: String) {}
    func uppercaseSelection(placeholder: String = "大写文字") {}
    func replaceAll(_ newText: String) {}
    func focus() {}
    func resign() {}
}

struct MarkdownEditor: View {
    @Binding var text: String
    let controller: MarkdownEditorController

    var body: some View {
        TextEditor(text: $text)
            .font(.system(size: 16))
            .scrollContentBackground(.hidden)
            .frame(minHeight: 420)
    }
}
#endif

// MARK: - 文章编辑（对齐 Web 后台）

enum EditorMode: String, CaseIterable, Identifiable {
    case edit = "内容"
    case preview = "预览"
    case compare = "对照"

    var id: String { rawValue }
}

struct PostDetailManageView: View {
    let post: Post?

    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @StateObject private var editor = MarkdownEditorController()

    @State private var title: String
    @State private var postID: String
    @State private var date: String
    @State private var tagsText: String
    @State private var hidden: Bool
    @State private var encOn: Bool
    @State private var password = ""
    @State private var content: String
    @State private var mode: EditorMode = .edit

    @State private var isSaving = false
    @State private var errorMessage: String?
    @State private var locked: Bool
    @State private var unlockPassword = ""
    @State private var isUnlocking = false
    @State private var unlockError: String?
    @State private var editorPassword = ""

    @State private var showDeleteConfirm = false
    @State private var showLockPrompt = false
    @State private var lockPassword = ""
    @State private var showFragmentPrompt = false
    @State private var fragmentPassword = ""
    @State private var isWorking = false

    init(post: Post?) {
        self.post = post
        let locked = post?.locked ?? false
        _title = State(initialValue: post?.title ?? "")
        _postID = State(initialValue: post?.id ?? "")
        _date = State(initialValue: post?.date ?? Self.today())
        _tagsText = State(initialValue: (post?.tags ?? []).joined(separator: ", "))
        _hidden = State(initialValue: post?.isHidden ?? false)
        _encOn = State(initialValue: (post?.enc ?? false) || locked)
        _content = State(initialValue: locked ? "" : (post?.content ?? ""))
        _locked = State(initialValue: locked)
    }

    private var isNew: Bool { post == nil }

    private var passwordHint: String {
        if locked { return "文章已加密，请先解锁正文。" }
        if post?.enc == true {
            return "留空表示沿用原口令；填写新口令则替换。"
        }
        return "启用加密时必填，至少 4 位。"
    }

    private var passwordPlaceholder: String {
        (post?.enc == true) ? "设置新口令（留空表示沿用原口令）" : "设置访问口令（启用加密时必填）"
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let errorMessage {
                        ErrorBanner(message: errorMessage)
                    }
                    metaCard
                    if encOn {
                        passwordCard
                    }
                    if locked {
                        lockCard
                    }
                    editorCard
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(Theme.canvas.ignoresSafeArea())
        .hideNavigationChrome()
        .confirmationDialog("删除这篇文章？", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
            Button("删除", role: .destructive) {
                Task { await deletePost() }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("删除后无法恢复。")
        }
        .alert("插入加密片段", isPresented: $showLockPrompt) {
            SecureField("访问口令（至少 4 位）", text: $lockPassword)
            Button("插入") { insertLockBlock() }
            Button("取消", role: .cancel) { lockPassword = "" }
        } message: {
            Text("选中的文字会包进 :::lock 片段，保存后由后端加密。")
        }
        .alert("解除加密片段", isPresented: $showFragmentPrompt) {
            SecureField("访问口令", text: $fragmentPassword)
            Button("解除") {
                Task { await unlockFragments() }
            }
            Button("取消", role: .cancel) { fragmentPassword = "" }
        } message: {
            Text("会用这个口令解除正文里所有加密片段。")
        }
    }

    // MARK: 顶栏

    private var topBar: some View {
        HStack(spacing: 12) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 16, weight: .semibold))
                    .frame(width: 34, height: 34)
                    .background(Theme.surfaceMuted, in: Circle())
            }
            .buttonStyle(.plain)

            Text(isNew ? "新建文章" : "编辑文章")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)

            Spacer()

            if isSaving || isWorking {
                ProgressView().controlSize(.small)
            }

            if !isNew {
                Menu {
                    Button(role: .destructive) {
                        showDeleteConfirm = true
                    } label: {
                        Label("删除文章", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(Theme.textSecondary)
                        .frame(width: 34, height: 34)
                }
                .buttonStyle(.plain)
            }

            Button {
                Task { await save() }
            } label: {
                Image(systemName: "checkmark")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .background(Theme.accent, in: Circle())
                    .opacity(isSaving ? 0.5 : 1)
            }
            .buttonStyle(.plain)
            .disabled(isSaving || isWorking)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Theme.border).frame(height: 0.5)
        }
    }

    // MARK: 元信息

    private var metaCard: some View {
        SectionCard {
            VStack(alignment: .leading, spacing: 14) {
                FormField(title: "标题") {
                    TextField("给文章起个标题", text: $title, axis: .vertical)
                        .lineLimit(1...4)
                        .font(.system(size: 20, weight: .semibold))
                }

                HStack(alignment: .top, spacing: 12) {
                    FormField(title: "链接 ID", hint: isNew ? "留空自动生成" : nil) {
                        TextField("链接 ID", text: $postID)
                            .disabled(!isNew)
                            .opacity(isNew ? 1 : 0.6)
                    }
                    FormField(title: "日期") {
                        TextField("2026-12-01", text: $date)
                    }
                }

                FormField(title: "标签", hint: "逗号分隔，例如：写作, 设计") {
                    TextField("标签", text: $tagsText)
                }

                Toggle("在前端隐藏", isOn: $hidden)
                    .tint(Theme.accent)
                Toggle("整篇加密", isOn: $encOn)
                    .tint(Theme.accent)
            }
        }
    }

    private var passwordCard: some View {
        SectionCard {
            VStack(alignment: .leading, spacing: 10) {
                Text("访问口令")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.textSecondary)
                SecureField(passwordPlaceholder, text: $password)
                    .font(.system(size: 16))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 11)
                    .background(Theme.field, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(Theme.border, lineWidth: 1)
                    )
                Text(passwordHint)
                    .font(.caption)
                    .foregroundStyle(Theme.textTertiary)
            }
        }
    }

    private var lockCard: some View {
        SectionCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "lock.fill")
                        .foregroundStyle(Theme.warning)
                    Text("正文已加密，输入口令解锁后编辑")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(Theme.textPrimary)
                }
                HStack(spacing: 10) {
                    SecureField("访问口令", text: $unlockPassword)
                        .font(.system(size: 16))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(Theme.field, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(Theme.border, lineWidth: 1)
                        )
                    Button {
                        Task { await unlock() }
                    } label: {
                        Text(isUnlocking ? "解锁中…" : "解锁")
                            .font(.system(size: 14, weight: .semibold))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(Theme.accent, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)
                    .disabled(isUnlocking)
                }
                if let unlockError {
                    Text(unlockError)
                        .font(.caption)
                        .foregroundStyle(Theme.danger)
                }
            }
        }
    }

    // MARK: 编辑器

    private var editorCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("模式", selection: $mode) {
                ForEach(EditorMode.allCases) { item in
                    Text(item.rawValue).tag(item)
                }
            }
            .pickerStyle(.segmented)

            markdownToolbar

            Group {
                switch mode {
                case .edit:
                    MarkdownEditor(text: $content, controller: editor)
                        .frame(minHeight: 440)
                case .preview:
                    ScrollView {
                        MarkdownView(markdown: content, baseURL: model.server?.url)
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(minHeight: 440)
                case .compare:
                    HStack(spacing: 0) {
                        MarkdownEditor(text: $content, controller: editor)
                        Divider()
                        ScrollView {
                            MarkdownView(markdown: content, baseURL: model.server?.url)
                                .padding(12)
                        }
                    }
                    .frame(height: 460)
                }
            }
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Theme.border, lineWidth: 1)
            )
            .opacity(locked ? 0.45 : 1)
            .allowsHitTesting(!locked)
        }
    }

    private var markdownToolbar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                tool("H1") { editor.prefixLines("# ") }
                tool("H2") { editor.prefixLines("## ") }
                tool("H3") { editor.prefixLines("### ") }
                Divider().frame(height: 18)
                tool("B") { editor.wrap("**", "**", placeholder: "加粗文字") }
                tool("I") { editor.wrap("*", "*", placeholder: "斜体文字") }
                tool("S") { editor.wrap("~~", "~~", placeholder: "删除线") }
                tool("AA") { editor.uppercaseSelection() }
                tool("引用") { editor.prefixLines("> ") }
                tool("代码") { editor.wrap("`", "`", placeholder: "code") }
                tool("链接") { editor.wrap("[", "](https://example.com)", placeholder: "文字") }
                tool("图片") { editor.wrap("![", "](https://example.com/a.png)", placeholder: "描述") }
                tool("• 列表") { editor.prefixLines("- ") }
                tool("1. 列表") { editor.prefixLines("1. ") }
                tool("—") { editor.insert("\n\n---\n\n") }
                tool("加密片段") { showLockPrompt = true }
                tool("解除片段") { showFragmentPrompt = true }
            }
            .padding(.vertical, 2)
        }
        .opacity(locked ? 0.45 : 1)
        .allowsHitTesting(!locked)
    }

    private func tool(_ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Theme.textSecondary)
                .padding(.horizontal, 9)
                .padding(.vertical, 7)
                .background(Theme.surfaceMuted, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    // MARK: 动作

    private func save() async {
        errorMessage = nil
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else {
            errorMessage = "请填写文章标题"
            return
        }
        if locked {
            errorMessage = "请先输入口令解锁后再保存"
            return
        }
        if encOn && password.isEmpty && editorPassword.isEmpty && post?.enc != true {
            errorMessage = "启用加密需要设置访问口令"
            return
        }
        if encOn && !password.isEmpty && password.count < 4 {
            errorMessage = "口令至少 4 位"
            return
        }

        isSaving = true
        defer { isSaving = false }

        var item: [String: JSONValue] = [
            "title": .string(trimmedTitle),
            "date": .string(date.trimmingCharacters(in: .whitespaces)),
            "tags": .string(tagsText.trimmingCharacters(in: .whitespaces)),
            "hidden": .bool(hidden),
            "enc": .bool(encOn),
            "content": .string(content)
        ]
        let idValue = post?.id ?? postID.trimmingCharacters(in: .whitespaces)
        if !idValue.isEmpty {
            item["id"] = .string(idValue)
        }
        if encOn {
            if !password.isEmpty {
                item["encPassword"] = .string(password)
            } else if !editorPassword.isEmpty {
                item["encPassword"] = .string(editorPassword)
            }
        }

        do {
            try await model.savePostItem(item)
            model.showToast("文章已保存")
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func unlock() async {
        guard let id = post?.id else { return }
        guard !unlockPassword.isEmpty else {
            unlockError = "请输入访问口令"
            return
        }
        isUnlocking = true
        unlockError = nil
        defer { isUnlocking = false }
        do {
            let plain = try await model.unlockPost(id: id, password: unlockPassword)
            content = plain
            editorPassword = unlockPassword
            locked = false
            unlockPassword = ""
            model.showToast("已解锁，可以编辑正文了")
        } catch {
            unlockError = error.localizedDescription
        }
    }

    private func insertLockBlock() {
        guard lockPassword.count >= 4 else {
            model.showToast("口令至少 4 位")
            return
        }
        let selected = editor.selectedText
        let inner = selected.isEmpty ? "这里是要加密的文字或图片 Markdown" : selected
        editor.insertBlock(":::lock \(lockPassword)\n\(inner)\n:::")
        lockPassword = ""
        model.showToast("已插入加密片段，保存后生效")
    }

    private func unlockFragments() async {
        let payloads = lockedPayloads()
        guard !payloads.isEmpty else {
            model.showToast("正文里没有加密片段")
            return
        }
        guard !fragmentPassword.isEmpty else {
            model.showToast("请输入访问口令")
            return
        }
        isWorking = true
        var success = 0
        var failure = 0
        for payload in payloads {
            do {
                let plain = try await model.unlockFragment(payload: payload, password: fragmentPassword)
                replaceLockedLine(payload: payload, with: plain)
                success += 1
            } catch {
                failure += 1
            }
        }
        isWorking = false
        fragmentPassword = ""
        if failure == 0 {
            model.showToast("已解除 \(success) 个加密片段")
        } else {
            model.showToast("解除 \(success) 个，失败 \(failure) 个")
        }
    }

    private func lockedPayloads() -> [String] {
        content
            .components(separatedBy: "\n")
            .compactMap { line in
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                guard trimmed.hasPrefix(":::locked ") else { return nil }
                let payload = String(trimmed.dropFirst(":::locked ".count))
                    .trimmingCharacters(in: .whitespaces)
                return payload.isEmpty ? nil : payload
            }
    }

    private func replaceLockedLine(payload: String, with plain: String) {
        var lines = content.components(separatedBy: "\n")
        var index = 0
        while index < lines.count {
            let trimmed = lines[index].trimmingCharacters(in: .whitespaces)
            if trimmed == ":::locked \(payload)" {
                lines[index] = plain
                if index + 1 < lines.count, lines[index + 1].trimmingCharacters(in: .whitespaces) == ":::" {
                    lines.remove(at: index + 1)
                }
            }
            index += 1
        }
        content = lines.joined(separator: "\n")
    }

    private func deletePost() async {
        guard let post else { return }
        isWorking = true
        defer { isWorking = false }
        do {
            try await model.delete(post)
            model.showToast("已删除")
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private static func today() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: Date())
    }
}
