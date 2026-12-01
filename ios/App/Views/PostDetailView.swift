import SwiftUI
import SimpleBlogKit

struct PostDetailView: View {
    let post: Post
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var current: Post
    @State private var showEditor = false
    @State private var showDeleteConfirm = false
    @State private var isDeleting = false

    init(post: Post) {
        self.post = post
        _current = State(initialValue: post)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(current.title)
                    .font(.title.bold())
                    .textSelection(.enabled)

                HStack(spacing: 8) {
                    Text(dateText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if current.isHidden {
                        Text("隐藏")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.secondary.opacity(0.15), in: Capsule())
                            .foregroundStyle(.secondary)
                    }
                    ForEach(current.allTags, id: \.self) { tag in
                        TagChip(text: tag)
                    }
                }

                Divider()

                if let content = current.content, !content.isEmpty {
                    MarkdownView(markdown: content, baseURL: model.server?.url)
                } else {
                    Text("这篇还没有正文。")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Theme.pageBackground)
        .navigationTitle(current.title)
        .navigationBarTitleDisplayModeInline()
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button {
                        showEditor = true
                    } label: {
                        Label("编辑", systemImage: "pencil")
                    }
                    Button(role: .destructive) {
                        showDeleteConfirm = true
                    } label: {
                        Label("删除", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .accessibilityLabel("更多操作")
            }
        }
        .sheet(isPresented: $showEditor) {
            PostEditorView(mode: .edit(current))
        }
        .onChange(of: showEditor) { _, presented in
            guard !presented,
                  let updated = model.posts.first(where: { $0.id == current.id })
            else { return }
            current = updated
        }
        .confirmationDialog("删除这篇文章？", isPresented: $showDeleteConfirm) {
            Button("删除", role: .destructive) {
                delete()
            }
        } message: {
            Text("文章会从服务器删除，且无法恢复。")
        }
        .disabled(isDeleting)
    }

    private func delete() {
        isDeleting = true
        Task {
            do {
                try await model.delete(current)
                dismiss()
            } catch {
                model.handle(error)
                isDeleting = false
            }
        }
    }

    private var dateText: String {
        if let date = current.date, !date.isEmpty {
            return date
        }
        guard let mtime = current.mtime else { return "" }
        let seconds = mtime > 100_000_000_000 ? mtime / 1000 : mtime
        return Date(timeIntervalSince1970: seconds)
            .formatted(date: .long, time: .omitted)
    }
}
