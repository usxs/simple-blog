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
                    if model.activeModule == "posts" {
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
                    } else {
                        ModuleHero(
                            title: model.siteModuleTitle(model.activeModule),
                            subtitle: moduleHeroSubtitle,
                            icon: model.siteModuleIcon(model.activeModule),
                            offset: scrollOffset,
                            titlePulse: titlePulse
                        )
                    }

                    moduleSwitcher

                    moduleContent
                }
            }
            .coordinateSpace(name: "home")
            .contentMargins(.top, 52, for: .scrollContent)
            .scrollDismissesKeyboard(.interactively)
            .refreshable {
                await model.loadSite()
                await refreshActive()
            }

            AdminTopBar(
                siteName: siteName,
                avatarText: model.site.avatarText,
                collapseProgress: collapseProgress,
                isSearching: $isSearching,
                searchText: $searchText,
                onAvatar: { showSettings = true },
                onCompose: { showComposer = true },
                pageTitle: model.siteModuleTitle(model.activeModule),
                searchPlaceholder: "搜索文章标题、标签或摘要",
                showsSearch: model.activeModule == "posts",
                showsCompose: model.activeModule == "posts"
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

    // MARK: 模块切换

    private var visibleModules: [AppModel.SiteModuleEntry] {
        let entries = model.siteModuleEntries.filter { $0.key != "home" }
        let enabled = entries.filter { $0.module.enabled ?? true }
        return enabled.isEmpty ? entries : enabled
    }

    private var moduleHeroSubtitle: String {
        let count = model.moduleCount(for: model.activeModule) ?? 0
        return "共 \(count) 项 · 与网页后台同步"
    }

    private var moduleSwitcher: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(visibleModules) { entry in
                    let selected = entry.key == model.activeModule
                    Button {
                        Haptics.tap()
                        withAnimation(Theme.spring) {
                            model.selectModule(entry.key)
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: model.siteModuleIcon(entry.key))
                                .font(.system(size: 12, weight: .semibold))
                            Text(entry.module.name ?? model.siteModuleTitle(entry.key))
                                .font(.system(size: 13, weight: selected ? .semibold : .regular))
                            if let count = model.moduleCount(for: entry.key), entry.key != "probe" {
                                Text("\(count)")
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundStyle(selected ? Theme.accent : Theme.textTertiary)
                            }
                        }
                        .foregroundStyle(selected ? Theme.accent : Theme.textSecondary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(
                            selected ? Theme.accent.opacity(0.12) : Theme.surfaceMuted,
                            in: Capsule()
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 6)
        }
    }

    @ViewBuilder
    private var moduleContent: some View {
        switch model.activeModule {
        case "posts":
            PostListView(
                posts: filteredPosts,
                baseURL: model.server?.url,
                isLoading: model.isLoadingPosts,
                onOpen: { editingPost = $0 },
                onPin: { togglePin($0) },
                onToggleHidden: { toggleHidden($0) },
                onDelete: { pendingDelete = $0 }
            )
        case "comments":
            CommentsView()
                .padding(.top, 4)
        case "links":
            LinksView()
        case "probe":
            ProbeView()
        default:
            if let module = model.module(model.activeModule) {
                ModuleFeedView(module: module)
            } else {
                ContentUnavailableView("模块不可用", systemImage: "square.grid.2x2")
                    .frame(maxWidth: .infinity, minHeight: 240)
            }
        }
    }

    private func refreshActive() async {
        switch model.activeModule {
        case "posts": await model.loadPosts()
        case "comments": await model.loadModule("comments")
        case "links": await model.loadLinks()
        case "probe": await model.loadProbe()
        default: await model.loadModule(model.activeModule)
        }
        await model.loadModules()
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

// MARK: - 模块页头

struct ModuleHero: View {
    let title: String
    let subtitle: String
    let icon: String
    let offset: CGFloat
    let titlePulse: CGFloat

    private var pull: CGFloat { max(0, offset) }
    private var scrolled: CGFloat { min(max(-offset, 0), 300) }
    private var heroScale: CGFloat {
        (titlePulse + min(pull / 900, 0.06)) * (1 - scrolled / 1600)
    }
    private var heroFade: Double {
        1 - Double(scrolled / 600)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 32, weight: .bold))
                .foregroundStyle(Theme.textPrimary)
                .scaleEffect(heroScale)
                .opacity(heroFade)
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .semibold))
                Text(subtitle)
                    .font(.system(size: 12))
            }
            .foregroundStyle(Theme.textTertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.top, 12)
    }
}

// MARK: - PreferenceKey

private struct HomeOffsetKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}
