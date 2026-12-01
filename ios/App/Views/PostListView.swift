import SwiftUI
import SimpleBlogKit

struct PostListView: View {
    @EnvironmentObject private var model: AppModel
    @State private var query = ""
    @State private var composing = false
    @State private var pendingDelete: Post?
    @State private var showDeleteConfirm = false

    var body: some View {
        List {
            if let message = model.errorMessage {
                Section {
                    ErrorBanner(message: message)
                }
            }

            ForEach(filtered) { post in
                NavigationLink(value: post) {
                    PostRow(post: post)
                }
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    Button(role: .destructive) {
                        pendingDelete = post
                        showDeleteConfirm = true
                    } label: {
                        Label("删除", systemImage: "trash")
                    }
                }
            }
        }
        .listStyle(.plain)
        .overlay {
            if filtered.isEmpty && !model.isLoadingPosts {
                ContentUnavailableView {
                    Label(
                        query.isEmpty ? "还没有文章" : "没有匹配的文章",
                        systemImage: query.isEmpty ? "doc.text" : "magnifyingglass"
                    )
                } description: {
                    Text(query.isEmpty ? "点右上角的笔，写下第一篇。" : "换个关键词试试。")
                }
            }
        }
        .navigationTitle(model.site.name ?? "文章")
        .navigationBarTitleDisplayModeInline()
        .searchable(text: $query, prompt: "搜索标题、标签或正文")
        .refreshable {
            await model.loadPosts()
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    composing = true
                } label: {
                    Image(systemName: "square.and.pencil")
                }
                .accessibilityLabel("写文章")
            }
        }
        .navigationDestination(for: Post.self) { post in
            PostDetailView(post: post)
        }
        .sheet(isPresented: $composing) {
            PostEditorView(mode: .new)
        }
        .confirmationDialog(
            "删除这篇文章？",
            isPresented: $showDeleteConfirm,
            presenting: pendingDelete
        ) { post in
            Button("删除《\(post.title)》", role: .destructive) {
                Task {
                    do {
                        try await model.delete(post)
                    } catch {
                        model.handle(error)
                    }
                }
            }
        } message: { _ in
            Text("文章会从服务器删除，且无法恢复。")
        }
        .task {
            if model.posts.isEmpty {
                await model.loadPosts()
            }
        }
    }

    private var filtered: [Post] {
        let keyword = query.trimmingCharacters(in: .whitespaces)
        guard !keyword.isEmpty else { return model.posts }
        return model.posts.filter { post in
            post.title.localizedCaseInsensitiveContains(keyword)
                || post.allTags.contains { $0.localizedCaseInsensitiveContains(keyword) }
                || post.summary.localizedCaseInsensitiveContains(keyword)
        }
    }
}

struct PostRow: View {
    let post: Post

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(post.title)
                    .font(.headline)
                    .lineLimit(2)
                if post.isHidden {
                    Text("隐藏")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.secondary.opacity(0.15), in: Capsule())
                        .foregroundStyle(.secondary)
                }
            }

            if !post.summary.isEmpty {
                Text(post.summary)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            HStack(spacing: 8) {
                Text(dateText)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                ForEach(post.allTags.prefix(3), id: \.self) { tag in
                    TagChip(text: tag)
                }
            }
        }
        .padding(.vertical, 4)
    }

    private var dateText: String {
        if let date = post.date, !date.isEmpty {
            return date
        }
        guard let mtime = post.mtime else { return "" }
        let seconds = mtime > 100_000_000_000 ? mtime / 1000 : mtime
        return Date(timeIntervalSince1970: seconds)
            .formatted(date: .numeric, time: .omitted)
    }
}
