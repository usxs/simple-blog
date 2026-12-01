import SwiftUI
import PhotosUI
import SimpleBlogKit

#if os(iOS)
import UIKit
#endif

// MARK: - Markdown 编辑器（带光标 / 选区控制）

#if os(iOS)
final class MarkdownEditorController: ObservableObject {
    weak var textView: UITextView?

    /// 用前缀 / 后缀包裹选区；没有选区时插入占位文字。
    func wrap(_ prefix: String, _ suffix: String = "", placeholder: String = "") {
        guard let textView else { return }
        let text = textView.text ?? ""
        let range = textView.selectedRange
        let ns = text as NSString
        let selected = ns.substring(with: range)
        let inner = selected.isEmpty ? placeholder : selected
        let replacement = prefix + inner + suffix
        let updated = ns.replacingCharacters(in: range, with: replacement)
        textView.text = updated
        let start = range.location + (prefix as NSString).length
        textView.selectedRange = NSRange(location: start, length: (inner as NSString).length)
        textView.delegate?.textViewDidChange?(textView)
        textView.becomeFirstResponder()
    }

    /// 在行首插入标记（标题、引用等）。
    func prefixLine(_ marker: String) {
        guard let textView else { return }
        let text = textView.text ?? ""
        let ns = text as NSString
        let location = textView.selectedRange.location
        var lineStart = location
        while lineStart > 0 && ns.character(at: lineStart - 1) != 10 { lineStart -= 1 }
        let updated = ns.replacingCharacters(in: NSRange(location: lineStart, length: 0), with: marker)
        textView.text = updated
        textView.selectedRange = NSRange(location: location + (marker as NSString).length, length: 0)
        textView.delegate?.textViewDidChange?(textView)
        textView.becomeFirstResponder()
    }

    func insert(_ text: String) {
        guard let textView else { return }
        let range = textView.selectedRange
        let ns = textView.text as NSString
        textView.text = ns.replacingCharacters(in: range, with: text)
        textView.selectedRange = NSRange(location: range.location + (text as NSString).length, length: 0)
        textView.delegate?.textViewDidChange?(textView)
        textView.becomeFirstResponder()
    }

    func focus() {
        textView?.becomeFirstResponder()
    }

    func resign() {
        textView?.resignFirstResponder()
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
    func wrap(_ prefix: String, _ suffix: String = "", placeholder: String = "") {}
    func prefixLine(_ marker: String) {}
    func insert(_ text: String) {}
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

// MARK: - 文章详情 / 编辑

struct PostDetailManageView: View {
    let post: Post?

    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    @State private var title: String
    @State private var content: String
    @State private var tagsText: String
    @State private var hidden: Bool
    @State private var pinned: Bool
    @State private var mode: Mode = .preview
    @State private var isSaving = false
    @State private var errorMessage: String?
    @State private var scrollOffset: CGFloat = 0
    @State private var coverColor: Color?
    @State private var showDeleteConfirm = false
    @State private var showDiscardConfirm = false
    @State private var coverItem: PhotosPickerItem?
    @State private var isUploadingCover = false
    @State private var savedOnce = false
    @State private var didAppear = false

    @StateObject private var editor = MarkdownEditorController()

    private enum Mode: String, CaseIterable, Identifiable {
        case preview, edit
        var id: String { rawValue }
        var title: String { self == .preview ? "预览" : "编辑" }
    }

    init(post: Post?) {
        self.post = post
        _title = State(initialValue: post?.title ?? "")
        _content = State(initialValue: post?.content ?? "")
        _tagsText = State(initialValue: (post?.allTags ?? []).joined(separator: ", "))
        _hidden = State(initialValue: post?.isHidden ?? true)
        _pinned = State(initialValue: post?.isPinned ?? false)
    }

    // MARK: 派生数据

    private var isNew: Bool { post == nil }

    private var coverURL: URL? {
        guard let base = model.server?.url else { return nil }
        return MarkdownMedia.firstImageURL(in: content, baseURL: base)
    }

    private var coverHeight: CGFloat { 300 }

    private var words: Int {
        content.filter { !$0.isWhitespace && !$0.isNewline }.count
    }

    private var tags: [String] {
        tagsText
            .split(whereSeparator: { $0 == "," || $0 == "，" })
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    private var isDirty: Bool {
        guard let post else {
            return !title.isEmpty || !content.isEmpty || !tagsText.isEmpty || hidden == false
        }
        return title != post.title
            || content != (post.content ?? "")
            || tagsText != post.allTags.joined(separator: ", ")
            || hidden != post.isHidden
            || pinned != post.isPinned
    }

    /// 1 = 顶栏还在封面之上；0 = 已滚过封面
    private var coverProgress: CGFloat {
        let passed = max(0, -scrollOffset)
        return min(1, max(0, 1 - (passed - 120) / 120))
    }

    private var headerForeground: Color {
        guard coverURL != nil, coverProgress > 0 else { return Theme.textPrimary }
        return CoverPalette.contrastText(on: coverColor)
    }

    var body: some View {
        ZStack(alignment: .top) {
            Theme.canvas.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    offsetReader
                    coverSection
                    metaSection
                    modePicker
                    bodySection
                    Color.clear.frame(height: 60)
                }
            }
            .coordinateSpace(name: "detailScroll")
            .scrollDismissesKeyboard(.interactively)
            .ignoresSafeArea(edges: .top)

            topBar
        }
        .hideNavigationChrome()
        .onChangeCompat(of: coverItem) { item in
            guard let item else { return }
            Task { await replaceCover(with: item) }
        }
        .task {
            guard !didAppear else { return }
            didAppear = true
            await loadCoverColor()
        }
        .onChangeCompat(of: content) { _ in
            Task { await loadCoverColor() }
        }
        .confirmationDialog("删除这篇文章？", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
            Button("删除", role: .destructive) { Task { await deletePost() } }
            Button("取消", role: .cancel) {}
        } message: {
            Text("删除后无法恢复。")
        }
        .confirmationDialog("放弃未保存的修改？", isPresented: $showDiscardConfirm, titleVisibility: .visible) {
            Button("放弃修改", role: .destructive) { dismiss() }
            Button("继续编辑", role: .cancel) {}
        }
        .alert("操作失败", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("好", role: .cancel) { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
    }

    // MARK: 滚动偏移

    private var offsetReader: some View {
        GeometryReader { proxy in
            Color.clear.preference(key: DetailOffsetKey.self, value: proxy.frame(in: .named("detailScroll")).minY)
        }
        .frame(height: 0)
        .onPreferenceChange(DetailOffsetKey.self) { value in
            scrollOffset = value
        }
    }

    // MARK: 顶栏

    private var topBar: some View {
        ZStack {
            topBarContent(foreground: headerForeground)
                .opacity(Double(coverProgress))
            topBarContent(foreground: Theme.textPrimary)
                .opacity(1 - Double(coverProgress))
        }
        .padding(.horizontal, 14)
        .frame(height: 52)
        .background(
            Rectangle()
                .fill(.ultraThinMaterial)
                .overlay(Theme.canvas.opacity(0.5))
                .opacity(1 - Double(coverProgress))
                .ignoresSafeArea(edges: .top)
        )
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Theme.border)
                .frame(height: 0.5)
                .opacity(1 - Double(coverProgress))
        }
    }

    private func topBarContent(foreground: Color) -> some View {
        HStack(spacing: 12) {
            Button(action: handleBack) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 17, weight: .semibold))
                    .frame(width: 36, height: 36)
                    .background(.ultraThinMaterial, in: Circle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(foreground)

            Spacer(minLength: 0)

            Button {
                withAnimation(Theme.snappy) {
                    mode = mode == .preview ? .edit : .preview
                }
                if mode == .edit {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        editor.focus()
                    }
                }
            } label: {
                Image(systemName: mode == .preview ? "pencil" : "eye")
                    .font(.system(size: 15, weight: .medium))
                    .frame(width: 36, height: 36)
                    .background(.ultraThinMaterial, in: Circle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(foreground)

            Menu {
                Button {
                    withAnimation(Theme.snappy) { pinned.toggle() }
                } label: {
                    Label(pinned ? "取消置顶" : "置顶文章", systemImage: pinned ? "pin.slash" : "pin")
                }
                Button {
                    coverItem = nil
                    showCoverPicker = true
                } label: {
                    Label("更换封面", systemImage: "photo")
                }
                Divider()
                Button(role: .destructive) {
                    showDeleteConfirm = true
                } label: {
                    Label("删除文章", systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 15, weight: .semibold))
                    .frame(width: 36, height: 36)
                    .background(.ultraThinMaterial, in: Circle())
            }
            .foregroundStyle(foreground)

            Button {
                Task { await save() }
            } label: {
                ZStack {
                    Circle().fill(Theme.accent)
                    if isSaving {
                        ProgressView().tint(.white).scaleEffect(0.7)
                    } else {
                        Image(systemName: "checkmark")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(.white)
                    }
                }
                .frame(width: 36, height: 36)
            }
            .buttonStyle(.plain)
            .disabled(isSaving || title.trimmingCharacters(in: .whitespaces).isEmpty)
            .opacity(title.trimmingCharacters(in: .whitespaces).isEmpty ? 0.5 : 1)
        }
    }

    // MARK: 封面

    private var coverSection: some View {
        ZStack(alignment: .bottomLeading) {
            if let coverURL {
                AsyncImage(url: coverURL) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else {
                        coverPlaceholder
                    }
                }
            } else {
                coverPlaceholder
            }

            LinearGradient(
                colors: [.clear, Theme.canvas.opacity(0.35), Theme.canvas],
                startPoint: .center,
                endPoint: .bottom
            )
            .frame(height: 140)
        }
        .frame(height: coverHeight)
        .frame(maxWidth: .infinity)
        .clipped()
        .overlay(alignment: .bottomTrailing) {
            Button {
                showCoverPicker = true
            } label: {
                Label(isUploadingCover ? "上传中…" : (coverURL == nil ? "添加封面" : "更换封面"), systemImage: "photo")
                    .font(.system(size: 12, weight: .medium))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(.ultraThinMaterial, in: Capsule())
                    .foregroundStyle(Theme.textPrimary)
            }
            .buttonStyle(.plain)
            .padding(16)
            .disabled(isUploadingCover)
        }
        .photosPicker(isPresented: $showCoverPicker, selection: $coverItem, matching: .images)
    }

    private var coverPlaceholder: some View {
        LinearGradient(
            colors: [
                (coverColor ?? Theme.accent).opacity(0.22),
                Theme.canvas
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .overlay(alignment: .center) {
            Image(systemName: "photo")
                .font(.system(size: 28, weight: .light))
                .foregroundStyle(Theme.textTertiary.opacity(0.6))
        }
    }

    // MARK: 元信息

    private var metaSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            TextField("文章标题", text: $title, axis: .vertical)
                .font(.system(size: 26, weight: .bold))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1...3)
                .textFieldStyle(.plain)

            HStack(spacing: 8) {
                metaChip(icon: "number", text: post?.id ?? "保存后自动生成")
                metaChip(icon: "calendar", text: post?.date ?? Self.today())
                metaChip(icon: "text.alignleft", text: "\(words) 字")
            }

            HStack(spacing: 6) {
                Text("标签")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textTertiary)
                TextField("用逗号分隔", text: $tagsText)
                    .font(.system(size: 13))
                    .textFieldStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Theme.border, lineWidth: 1)
            )

            HStack(spacing: 10) {
                statusToggle(title: "发布", isOn: Binding(
                    get: { !hidden },
                    set: { hidden = !$0 }
                ), tint: Theme.success)
                statusToggle(title: "置顶", isOn: $pinned, tint: Theme.accent)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 6)
        .padding(.bottom, 16)
    }

    private func metaChip(icon: String, text: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .medium))
            Text(text)
                .font(.system(size: 11))
                .lineLimit(1)
        }
        .foregroundStyle(Theme.textTertiary)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Theme.surfaceMuted, in: Capsule())
    }

    private func statusToggle(title: String, isOn: Binding<Bool>, tint: Color) -> some View {
        Button {
            withAnimation(Theme.snappy) { isOn.wrappedValue.toggle() }
            Haptics.tap()
        } label: {
            HStack(spacing: 6) {
                Circle()
                    .fill(isOn.wrappedValue ? tint : Theme.textTertiary.opacity(0.35))
                    .frame(width: 6, height: 6)
                Text(title)
                    .font(.system(size: 13, weight: .medium))
            }
            .foregroundStyle(isOn.wrappedValue ? Theme.textPrimary : Theme.textTertiary)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(
                isOn.wrappedValue ? tint.opacity(0.12) : Theme.surfaceMuted,
                in: Capsule()
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: 模式切换

    private var modePicker: some View {
        HStack(spacing: 0) {
            ForEach(Mode.allCases) { item in
                Button {
                    withAnimation(Theme.snappy) { mode = item }
                } label: {
                    Text(item.title)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(mode == item ? Theme.textPrimary : Theme.textTertiary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background(
                            mode == item ? Theme.surface : Color.clear,
                            in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(Theme.surfaceMuted, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .padding(.horizontal, 20)
        .padding(.bottom, 14)
    }

    // MARK: 正文

    private var bodySection: some View {
        VStack(alignment: .leading, spacing: 0) {
            if mode == .preview {
                if content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text("还没有正文，切到「编辑」开始写吧。")
                        .font(.system(size: 14))
                        .foregroundStyle(Theme.textTertiary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 20)
                        .padding(.top, 8)
                } else {
                    MarkdownView(markdown: content, baseURL: model.server?.url)
                        .padding(.horizontal, 20)
                }
            } else {
                MarkdownEditor(text: $content, controller: editor)
                    .frame(height: 460)
                    .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                            .strokeBorder(Theme.border, lineWidth: 1)
                    )
                    .padding(.horizontal, 20)
                    .toolbar {
                        ToolbarItemGroup(placement: .keyboard) {
                            editorToolbar
                        }
                    }
            }
        }
    }

    private var editorToolbar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 14) {
                toolbarButton("textformat.size", "标题") { editor.prefixLine("## ") }
                toolbarButton("bold", "加粗") { editor.wrap("**", "**", placeholder: "加粗文字") }
                toolbarButton("italic", "斜体") { editor.wrap("_", "_", placeholder: "斜体文字") }
                toolbarButton("chevron.left.forwardslash.chevron.right", "代码") { editor.wrap("`", "`", placeholder: "code") }
                toolbarButton("text.quote", "引用") { editor.prefixLine("> ") }
                toolbarButton("link", "链接") { editor.wrap("[", "](https://)", placeholder: "链接文字") }
                toolbarButton("list.bullet", "列表") { editor.prefixLine("- ") }

                PhotosPicker(selection: $coverItem, matching: .images) {
                    Image(systemName: "photo")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(Theme.accent)
                }
                .onChangeCompat(of: coverItem) { item in
                    guard let item else { return }
                    Task { await insertImage(with: item) }
                }

                toolbarButton("eye", "预览") {
                    editor.resign()
                    withAnimation(Theme.snappy) { mode = .preview }
                }
            }
            .padding(.horizontal, 4)
        }
    }

    private func toolbarButton(_ icon: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(Theme.accent)
                .frame(width: 28, height: 28)
                .accessibilityLabel(label)
        }
        .buttonStyle(.plain)
    }

    // MARK: 操作

    private func handleBack() {
        if isDirty {
            showDiscardConfirm = true
        } else {
            dismiss()
        }
    }

    private func save() async {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTitle.isEmpty else {
            errorMessage = "标题不能为空"
            return
        }
        isSaving = true
        defer { isSaving = false }
        let draft = PostDraft(
            id: post?.id,
            title: cleanTitle,
            content: content,
            tags: tags,
            hidden: hidden,
            pinned: pinned,
            date: post?.date
        )
        do {
            try await model.save(draft)
            savedOnce = true
            model.showToast("已保存")
            Haptics.success()
            dismiss()
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }

    private func deletePost() async {
        guard let post else {
            dismiss()
            return
        }
        do {
            try await model.delete(post)
            model.showToast("已删除")
            dismiss()
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }

    private func loadCoverColor() async {
        guard let url = coverURL else {
            coverColor = nil
            return
        }
        if let color = await CoverPalette.topColor(from: url) {
            withAnimation(.easeInOut(duration: 0.35)) {
                coverColor = color
            }
        }
    }

    private func replaceCover(with item: PhotosPickerItem) async {
        guard let data = try? await item.loadTransferable(type: Data.self) else { return }
        isUploadingCover = true
        defer { isUploadingCover = false }
        do {
            let url = try await model.uploadImage(data: data, filename: "cover-\(Int(Date().timeIntervalSince1970)).jpg")
            content = Self.replacingCover(in: content, with: url)
            await loadCoverColor()
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }

    private func insertImage(with item: PhotosPickerItem) async {
        guard let data = try? await item.loadTransferable(type: Data.self) else { return }
        isUploadingCover = true
        defer { isUploadingCover = false }
        do {
            let url = try await model.uploadImage(data: data, filename: "image-\(Int(Date().timeIntervalSince1970)).jpg")
            editor.insert("\n![](" + url + ")\n")
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }

    private static func replacingCover(in markdown: String, with url: String) -> String {
        let patterns = [
            #"!\[([^\]]*)\]\(([^)\s]+)\)"#,
            #"<img[^>]+src=\"[^\"]+\"[^>]*>"#
        ]
        for pattern in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern, options: []),
               let match = regex.firstMatch(in: markdown, options: [], range: NSRange(markdown.startIndex..<markdown.endIndex, in: markdown)),
               let range = Range(match.range, in: markdown) {
                let replacement = "![](\(url))"
                return markdown.replacingCharacters(in: range, with: replacement)
            }
        }
        return "![](\(url))\n\n" + markdown
    }

    private static func today() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: Date())
    }

    // MARK: 状态

    @State private var showCoverPicker = false
}

// MARK: - PreferenceKey

private struct DetailOffsetKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}
