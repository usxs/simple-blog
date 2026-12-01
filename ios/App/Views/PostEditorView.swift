import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import SimpleBlogKit

struct PostEditorView: View {
    enum Mode {
        case new
        case edit(Post)
    }

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var model: AppModel

    @State private var title: String
    @State private var content: String
    @State private var tagsText: String
    @State private var hidden: Bool
    @State private var isSaving = false
    @State private var isUploading = false
    @State private var error: String?
    @State private var showPreview = false
    @State private var pickerItem: PhotosPickerItem?

    private let mode: Mode
    private let originalID: String?
    private let originalDate: String?

    init(mode: Mode) {
        self.mode = mode
        switch mode {
        case .new:
            _title = State(initialValue: "")
            _content = State(initialValue: "")
            _tagsText = State(initialValue: "")
            _hidden = State(initialValue: false)
            originalID = nil
            originalDate = nil
        case .edit(let post):
            _title = State(initialValue: post.title)
            _content = State(initialValue: post.content ?? "")
            _tagsText = State(initialValue: post.allTags.joined(separator: ", "))
            _hidden = State(initialValue: post.isHidden)
            originalID = post.id
            originalDate = post.date
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    FormField(title: "标题") {
                        TextField("给文章起个标题", text: $title)
                            .textFieldStyle(.plain)
                            .font(.title3.weight(.semibold))
                    }

                    FormField(title: "标签", hint: "用逗号分隔，例如：技术, 随笔") {
                        TextField("技术, 随笔", text: $tagsText)
                            .textFieldStyle(.plain)
                            .autocorrectionDisabled()
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 12) {
                            Text("正文")
                                .font(.subheadline.weight(.semibold))
                            Spacer()
                            Button {
                                showPreview = true
                            } label: {
                                Label("预览", systemImage: "eye")
                                    .font(.footnote.weight(.medium))
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(Theme.accent)

                            PhotosPicker(selection: $pickerItem, matching: .images) {
                                Label(
                                    isUploading ? "上传中…" : "插入图片",
                                    systemImage: "photo.badge.plus"
                                )
                                .font(.footnote.weight(.medium))
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(Theme.accent)
                            .disabled(isUploading || isSaving)
                        }

                        TextEditor(text: $content)
                            .font(.system(.body, design: .monospaced))
                            .scrollContentBackground(.hidden)
                            .frame(minHeight: 340)
                            .padding(10)
                            .background(
                                Theme.fieldBackground,
                                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(Theme.separator.opacity(0.35))
                            )
                            .overlay(alignment: .topLeading) {
                                if content.isEmpty {
                                    Text("支持 Markdown：# 标题、**加粗**、``` 代码块、![图片](地址)")
                                        .font(.footnote)
                                        .foregroundStyle(.tertiary)
                                        .padding(.horizontal, 15)
                                        .padding(.vertical, 18)
                                        .allowsHitTesting(false)
                                }
                            }
                    }

                    Toggle("隐藏文章（不在公开列表展示）", isOn: $hidden)
                        .font(.subheadline)

                    if let error {
                        ErrorBanner(message: error)
                    }
                }
                .padding(20)
            }
            .background(Theme.pageBackground)
            .navigationTitle(isNew ? "写文章" : "编辑文章")
            .navigationBarTitleDisplayModeInline()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") {
                        dismiss()
                    }
                    .disabled(isSaving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        save()
                    } label: {
                        if isSaving {
                            ProgressView()
                        } else {
                            Text("保存").fontWeight(.semibold)
                        }
                    }
                    .disabled(isSaving || isUploading)
                }
            }
            .sheet(isPresented: $showPreview) {
                previewSheet
            }
            .onChange(of: pickerItem) { _, item in
                upload(item)
            }
        }
    }

    private var isNew: Bool {
        if case .new = mode {
            return true
        }
        return false
    }

    private var previewSheet: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(title.isEmpty ? "无标题" : title)
                        .font(.title2.bold())
                    MarkdownView(markdown: content, baseURL: model.server?.url)
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(Theme.pageBackground)
            .navigationTitle("预览")
            .navigationBarTitleDisplayModeInline()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") {
                        showPreview = false
                    }
                }
            }
        }
    }

    private func save() {
        guard !isSaving else { return }
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else {
            error = "标题不能为空"
            return
        }

        let tags = tagsText
            .split(whereSeparator: { $0 == "," || $0 == "，" })
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }

        let draft = PostDraft(
            id: originalID,
            title: trimmedTitle,
            content: content,
            tags: tags,
            hidden: hidden,
            date: originalDate
        )

        error = nil
        isSaving = true
        Task {
            do {
                try await model.save(draft)
                dismiss()
            } catch {
                self.error = (error as? APIError)?.message ?? error.localizedDescription
            }
            isSaving = false
        }
    }

    private func upload(_ item: PhotosPickerItem?) {
        guard let item else { return }
        isUploading = true
        error = nil
        Task {
            do {
                guard let data = try await item.loadTransferable(type: Data.self) else {
                    throw APIError(kind: .decoding, message: "无法读取所选图片")
                }
                let ext = item.supportedContentTypes.first?.preferredFilenameExtension ?? "jpg"
                let name = "photo-\(Int(Date().timeIntervalSince1970)).\(ext)"
                let markdown = try await model.uploadImage(data: data, filename: name)
                content += (content.isEmpty ? "" : "\n\n") + markdown
            } catch {
                self.error = (error as? APIError)?.message ?? error.localizedDescription
            }
            isUploading = false
            pickerItem = nil
        }
    }
}
