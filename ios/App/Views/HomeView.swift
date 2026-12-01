import SwiftUI
import SimpleBlogKit

/// 工作台首页：悬浮毛玻璃顶栏 + 可滚动页头 + 文章卡片列表。
struct HomeView: View {
    @EnvironmentObject private var model: AppModel

    @State private var isSearching = false
    @State private var searchText = ""
    @State private var selectedFilter: PostFilter = .all
    @State private var selectedTag: String?
    @State private var scrollOffset: CGFloat = 0
    @State private var titlePulse: CGFloat = 1
    @State private var isRebounding = false
    @State private var showSettings = false
    @State private var showComposer = false
    @State private var editingPost: Post?
    @State private var pendingDelete: Post?
    @State private var errorText: String?
    @State private var didLoad = false

    private var collapseProgress: CGFloat {
        min(1, max(0, -scrollOffset / 110))
    }

    private var siteName: String {
        model.site.name ?? "Nook"
    }

    private var stats: WorkbenchStats {
        WorkbenchStats(
            total: model.posts.count,
            drafts: model.posts.filter(\.isHidden).count,
            pendingComments: model.comments.filter(\.isPending).count,
            pinned: model.posts.filter(\.isPinned).count
        )
    }

    private var allTags: [String] {
        Array(Set(model.posts.flatMap(\.allTags))).sorted { $0.localizedCompare($1) == .orderedAscending }
    }

    private var filteredPosts: [Post] {
        var list = model.posts

        if let selectedTag {
            list = list.filter { $0.allTags.contains(selectedTag) }
        }
        list = list.filter { selectedFilter.matches($0) }

        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return list }
        return list.filter { post in
            post.title.localizedCaseInsensitiveContains(query)
                || post.allTags.contains { $0.localizedCaseInsensitiveContains(query) }
                || post.summary.localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        ZStack(alignment: .top) {
            Theme.canvas.ignoresSafeArea()

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    offsetReader
                    AdminHeaderContent(
                        siteName: siteName,
                        subtitle: model.site.subtitle ?? "",
                        stats: stats,
                        offset: scrollOffset,
                        titlePulse: titlePulse,
                        filters: PostFilter.allCases,
                        selectedFilter: $selectedFilter,
                        tags: allTags,
                        selectedTag: $selectedTag
                    )
                    PostListView(
                        posts: filteredPosts,
                        baseURL: model.server?.url,
                        isLoading: model.isLoadingPosts,
                        onOpen: { editingPost = $0 },
                        onPin: { togglePin($0) },
                        onToggleHidden: { toggleHidden($0) },
                        onDelete: { pendingDelete = $0 }
                    )
                }
            }
            .coordinateSpace(name: "home")
            .contentMargins(.top, 52, for: .scrollContent)
            .scrollDismissesKeyboard(.interactively)
            .refreshable {
                await model.loadSite()
                await model.loadPosts()
            }

            AdminTopBar(
                siteName: siteName,
                avatarText: model.site.avatarText,
                collapseProgress: collapseProgress,
                isSearching: $isSearching,
                searchText: $searchText,
                onAvatar: { showSettings = true },
                onCompose: { showComposer = true }
            )
        }
        .overlay(alignment: .top) {
            if let toast = model.toast {
                ToastView(text: toast)
                    .padding(.top, 64)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: model.toast)
        .task {
            guard !didLoad else { return }
            didLoad = true
            if model.posts.isEmpty {
                await model.loadPosts()
            }
            if model.comments.isEmpty {
                await model.loadModule("comments")
            }
        }
        .sheet(isPresented: $showComposer) {
            PostDetailManageView(post: nil)
                .environmentObject(model)
        }
        .sheet(item: $editingPost) { post in
            PostDetailManageView(post: post)
                .environmentObject(model)
        }
        .sheet(isPresented: $showSettings) {
            SettingsView()
                .environmentObject(model)
        }
        .confirmationDialog(
            "删除这篇文章？",
            isPresented: Binding(
                get: { pendingDelete != nil },
                set: { if !$0 { pendingDelete = nil } }
            ),
            presenting: pendingDelete
        ) { post in
            Button("删除", role: .destructive) {
                Task { await delete(post) }
            }
            Button("取消", role: .cancel) {
                pendingDelete = nil
            }
        } message: { post in
            Text("《\(post.title)》删除后无法恢复。")
        }
        .alert("操作失败", isPresented: Binding(
            get: { errorText != nil },
            set: { if !$0 { errorText = nil } }
        )) {
            Button("好", role: .cancel) { errorText = nil }
        } message: {
            Text(errorText ?? "")
        }
    }

    // MARK: 滚动偏移与下拉回弹

    private var offsetReader: some View {
        GeometryReader { proxy in
            Color.clear.preference(
                key: HomeOffsetKey.self,
                value: proxy.frame(in: .named("home")).minY
            )
        }
        .frame(height: 0)
        .onPreferenceChange(HomeOffsetKey.self) { value in
            scrollOffset = value
            if value > 30 {
                reboundTitle()
            }
        }
    }

    private func reboundTitle() {
        guard !isRebounding else { return }
        isRebounding = true
        withAnimation(Theme.bouncy) {
            titlePulse = 1.05
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            withAnimation(Theme.spring) {
                titlePulse = 1
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                isRebounding = false
            }
        }
    }

    // MARK: 操作

    private func togglePin(_ post: Post) {
        Task {
            do {
                try await model.save(
                    PostDraft(
                        id: post.id,
                        title: post.title,
                        content: post.content ?? "",
                        tags: post.allTags,
                        hidden: post.isHidden,
                        pinned: !post.isPinned,
                        date: post.date
                    )
                )
                Haptics.tap()
                model.showToast(post.isPinned ? "已取消置顶" : "已置顶")
            } catch {
                errorText = error.localizedDescription
            }
        }
    }

    private func toggleHidden(_ post: Post) {
        Task {
            do {
                try await model.save(
                    PostDraft(
                        id: post.id,
                        title: post.title,
                        content: post.content ?? "",
                        tags: post.allTags,
                        hidden: !post.isHidden,
                        pinned: post.isPinned,
                        date: post.date
                    )
                )
                model.showToast(post.isHidden ? "已发布" : "已转为草稿")
            } catch {
                errorText = error.localizedDescription
            }
        }
    }

    private func delete(_ post: Post) async {
        do {
            try await model.delete(post)
            model.showToast("已删除")
            Haptics.success()
        } catch {
            errorText = error.localizedDescription
        }
        pendingDelete = nil
    }
}

// MARK: - PreferenceKey

private struct HomeOffsetKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}
