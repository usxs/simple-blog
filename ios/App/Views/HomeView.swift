import SwiftUI
import SimpleBlogKit

// MARK: - 滚动位置

private struct ScrollOffsetKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

private struct TabFrameKey: PreferenceKey {
    static var defaultValue: [String: CGRect] = [:]
    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue()) { _, new in new }
    }
}

private struct TabScrollKey: PreferenceKey {
    static var defaultValue: CGPoint = .zero
    static func reduce(value: inout CGPoint, nextValue: () -> CGPoint) {
        value = nextValue()
    }
}

// MARK: - 首页

struct HomeView: View {
    @EnvironmentObject private var model: AppModel

    @State private var showSettings = false
    @State private var showCompose = false
    @State private var showModuleCompose = false
    @State private var editingItem: ItemBox?
    @State private var searchExpanded = false
    @FocusState private var searchFocused: Bool

    @State private var scrollOffset: CGFloat = 0
    @State private var largeTitleBounce: CGFloat = 1
    @State private var scrollStopTask: Task<Void, Never>?
    @State private var coverColor: Color?
    @State private var underlineStretch: CGFloat = 1
    @State private var tabFrames: [String: CGRect] = [:]
    @State private var tabScrollOffset: CGFloat = 0
    @State private var tabContentWidth: CGFloat = 0
    @State private var tabViewportWidth: CGFloat = 0

    private var scrolled: Bool { scrollOffset < -46 }
    private var compactTitleOpacity: CGFloat { min(1, max(0, (-scrollOffset - 34) / 44)) }

    private var activeLabel: String {
        model.activeModuleInfo?.label ?? model.site.moduleName(model.activeModule, fallback: "文章")
    }

    private var barTextColor: Color {
        CoverPalette.contrastText(on: coverColor)
    }

    private var tabs: [ContentModule] {
        let enabled = model.modules.filter { module in
            model.site.moduleEnabled(module.key, fallback: true)
        }
        return enabled.isEmpty ? model.modules : enabled
    }

    var body: some View {
        ZStack(alignment: .top) {
            Theme.pageBackground.ignoresSafeArea()

            ScrollView {
                LazyVStack(spacing: 0) {
                    offsetReader
                    hero
                    moduleTabs
                    content
                        .padding(.horizontal, 16)
                        .padding(.top, 12)
                        .padding(.bottom, 120)
                }
            }
            .coordinateSpace(name: "home")
            .scrollIndicators(.hidden)
            .contentMargins(.top, 52, for: .scrollContent)
            .onPreferenceChange(ScrollOffsetKey.self) { value in
                handleScroll(value)
            }
            .refreshable {
                await model.refreshActive()
                await loadCoverColor()
            }

            topBar
        }
        .navigationDestination(for: Post.self) { post in
            PostDetailView(post: post)
        }
        .sheet(isPresented: $showSettings) {
            SettingsView()
                .environmentObject(model)
        }
        .sheet(isPresented: $showCompose) {
            PostEditorView(mode: .new)
                .environmentObject(model)
        }
        .sheet(isPresented: $showModuleCompose) {
            if let module = model.activeModuleInfo, !module.isPost, !module.isComment {
                ModuleItemEditorView(module: module, item: nil)
                    .environmentObject(model)
            }
        }
        .sheet(item: $editingItem) { box in
            ModuleItemEditorView(module: box.module, item: box.item)
                .environmentObject(model)
        }
        .task {
            await loadCoverColor()
        }
        .onChangeCompat(of: model.activeModule) { _ in
            searchExpanded = false
            searchFocused = false
            Task { await loadCoverColor() }
        }
        .onChangeCompat(of: model.posts.count) { _ in
            Task { await loadCoverColor() }
        }
    }

    private var offsetReader: some View {
        GeometryReader { proxy in
            Color.clear.preference(
                key: ScrollOffsetKey.self,
                value: proxy.frame(in: .named("home")).minY
            )
        }
        .frame(height: 0)
    }

    // MARK: 顶部悬浮栏（毛玻璃、内容穿透）

    private var topBar: some View {
        HStack(spacing: 12) {
            Button {
                showSettings = true
                Haptics.tap()
            } label: {
                AvatarBadge(text: model.site.avatarText ?? model.site.name, size: 34, monochrome: scrolled)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("设置")

            if searchExpanded {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    TextField("搜索标题或标签", text: $model.searchText)
                        .focused($searchFocused)
                        .textFieldStyle(.plain)
                        .submitLabel(.search)
                        .onSubmit { searchFocused = false }
                    if !model.searchText.isEmpty {
                        Button {
                            model.searchText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.tertiary)
                        }
                        .buttonStyle(.plain)
                    }
                    Button {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                            searchExpanded = false
                        }
                        searchFocused = false
                        model.searchText = ""
                    } label: {
                        Text("取消")
                            .font(.footnote)
                            .foregroundStyle(Theme.accent)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(.thinMaterial, in: Capsule())
                .transition(.scale(scale: 0.72, anchor: .trailing).combined(with: .opacity))
            } else {
                Text(activeLabel)
                    .font(.headline)
                    .foregroundStyle(barTextColor)
                    .opacity(compactTitleOpacity)
                    .lineLimit(1)
                    .animation(.easeOut(duration: 0.18), value: compactTitleOpacity)

                Spacer(minLength: 0)

                Button {
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.72)) {
                        searchExpanded = true
                    }
                    searchFocused = true
                    Haptics.tap()
                } label: {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(barTextColor)
                        .frame(width: 34, height: 34)
                        .background(.thinMaterial, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("搜索")

                Button {
                    showCompose = true
                    Haptics.tap()
                } label: {
                    Image(systemName: "square.and.pencil")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(barTextColor)
                        .frame(width: 34, height: 34)
                        .background(.thinMaterial, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("写文章")
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 10)
        .background(.ultraThinMaterial)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Theme.separator.opacity(scrolled ? 0.25 : 0))
                .frame(height: 0.5)
        }
        .animation(.easeInOut(duration: 0.2), value: scrolled)
    }

    // MARK: 大标题与封面

    private var hero: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                AvatarBadge(text: model.site.avatarText ?? model.site.name, size: 54)
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.site.name ?? model.site.title ?? "简单博客")
                        .font(.title3.bold())
                        .foregroundStyle(barTextColor)
                    Text(model.site.subtitle ?? model.serverDisplay)
                        .font(.caption)
                        .foregroundStyle(barTextColor.opacity(0.72))
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }

            Text(activeLabel)
                .font(.system(size: 34, weight: .bold, design: .rounded))
                .foregroundStyle(barTextColor)
                .scaleEffect(largeTitleBounce, anchor: .leading)
                .opacity(min(1, max(0.35, 1 + scrollOffset / 220)))
                .padding(.top, 6)

            if let module = model.activeModuleInfo {
                Text(summaryLine(for: module))
                    .font(.footnote)
                    .foregroundStyle(barTextColor.opacity(0.7))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.top, 18)
        .padding(.bottom, 18)
        .background(heroBackground)
    }

    @ViewBuilder
    private var heroBackground: some View {
        if let coverColor {
            LinearGradient(
                colors: [coverColor, coverColor.opacity(0.55), Theme.pageBackground],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        } else {
            LinearGradient(
                colors: [Theme.accent.opacity(0.16), Theme.pageBackground],
                startPoint: .topLeading,
                endPoint: .bottom
            )
        }
    }

    private func summaryLine(for module: ContentModule) -> String {
        switch module.kind {
        case "post": return "\(model.posts.count) 篇"
        case "comment": return "\(model.comments.count) 条"
        default: return "\(module.count ?? model.moduleItems[module.key]?.count ?? 0) 项"
        }
    }

    // MARK: 模块切换（双弹簧下划线 + 两端渐变遮罩）

    private var moduleTabs: some View {
        GeometryReader { viewport in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 22) {
                    ForEach(tabs) { module in
                        tabButton(module)
                            .background(
                                GeometryReader { proxy in
                                    Color.clear.preference(
                                        key: TabFrameKey.self,
                                        value: [module.key: proxy.frame(in: .named("tabRow"))]
                                    )
                                }
                            )
                    }
                }
                .padding(.horizontal, 20)
                .background(
                    GeometryReader { proxy in
                        Color.clear.preference(
                            key: TabScrollKey.self,
                            value: CGPoint(
                                x: -proxy.frame(in: .named("tabRow")).minX,
                                y: proxy.size.width
                            )
                        )
                    }
                )
            }
            .coordinateSpace(name: "tabRow")
            .onPreferenceChange(TabScrollKey.self) { value in
                tabScrollOffset = value.x
                tabContentWidth = value.y
                tabViewportWidth = viewport.size.width
            }
            .onPreferenceChange(TabFrameKey.self) { frames in
                tabFrames = frames
            }
            .mask(tabMask)
        }
        .frame(height: 44)
        .background(.ultraThinMaterial)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Theme.separator.opacity(0.18))
                .frame(height: 0.5)
        }
    }

    private var tabMask: some View {
        HStack(spacing: 0) {
            LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing)
                .frame(width: tabScrollOffset > 4 ? 22 : 0)
            Rectangle().fill(.black)
            LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                .frame(width: showsTrailingFade ? 22 : 0)
        }
        .animation(.easeInOut(duration: 0.2), value: tabScrollOffset)
        .animation(.easeInOut(duration: 0.2), value: tabContentWidth)
    }

    private var showsTrailingFade: Bool {
        tabViewportWidth > 0 && tabScrollOffset + tabViewportWidth < tabContentWidth - 4
    }

    private func tabButton(_ module: ContentModule) -> some View {
        Button {
            select(module)
        } label: {
            VStack(spacing: 6) {
                Text(module.label)
                    .font(.subheadline.weight(model.activeModule == module.key ? .semibold : .regular))
                    .foregroundStyle(model.activeModule == module.key ? Color.primary : Color.secondary)
                    .scaleEffect(model.activeModule == module.key ? 1.04 : 1)
                ZStack {
                    if model.activeModule == module.key, let frame = tabFrames[module.key] {
                        Capsule()
                            .fill(Theme.accent)
                            .frame(width: max(8, frame.width * underlineStretch), height: 3)
                    }
                }
                .frame(height: 3)
            }
            .padding(.top, 10)
            .padding(.bottom, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(.spring(response: 0.34, dampingFraction: 0.66), value: model.activeModule)
    }

    private func select(_ module: ContentModule) {
        guard module.key != model.activeModule else { return }
        Haptics.tap()
        // 双弹簧：下划线先被拉伸，再用第二个弹簧回弹到目标宽度。
        withAnimation(.spring(response: 0.3, dampingFraction: 0.62)) {
            underlineStretch = 1.35
            model.selectModule(module.key)
        }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 160_000_000)
            withAnimation(.spring(response: 0.26, dampingFraction: 0.5)) {
                underlineStretch = 1
            }
        }
    }

    // MARK: 内容

    @ViewBuilder
    private var content: some View {
        if let module = model.activeModuleInfo {
            if module.isPost {
                postsContent
            } else if module.isComment {
                CommentsView()
            } else {
                moduleItemsContent(module)
            }
        } else {
            ProgressView("加载中…")
                .frame(maxWidth: .infinity)
                .padding(.top, 60)
        }
    }

    private var filteredPosts: [Post] {
        let keyword = model.searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !keyword.isEmpty else { return model.posts }
        return model.posts.filter { post in
            post.title.lowercased().contains(keyword)
                || post.summary.lowercased().contains(keyword)
                || post.allTags.contains { $0.lowercased().contains(keyword) }
        }
    }

    private var postsContent: some View {
        LazyVStack(spacing: 10) {
            ForEach(filteredPosts) { post in
                NavigationLink(value: post) {
                    PostRow(post: post)
                }
                .buttonStyle(.plain)
            }
            if filteredPosts.isEmpty && !model.isLoadingPosts {
                emptyState(title: model.searchText.isEmpty ? "还没有文章" : "没有匹配的文章",
                           subtitle: "点右上角的笔开始写第一篇。",
                           symbol: "doc.text")
            }
        }
    }

    private func moduleItemsContent(_ module: ContentModule) -> some View {
        let items = model.moduleItems[module.key] ?? []
        let keyword = model.searchText.lowercased()
        let filtered = keyword.isEmpty
            ? items
            : items.filter { item in
                (module.fields ?? []).contains { field in
                    (item[field.key]?.stringValue ?? "").lowercased().contains(keyword)
                }
            }
        return LazyVStack(spacing: 10) {
            ForEach(Array(filtered.enumerated()), id: \.offset) { _, item in
                Button {
                    editingItem = ItemBox(module: module, item: item)
                } label: {
                    moduleItemRow(module: module, item: item)
                }
                .buttonStyle(.plain)
            }
            if filtered.isEmpty {
                emptyState(title: "暂无\(module.label)",
                           subtitle: "点右下角按钮新增。",
                           symbol: moduleSymbol(module.icon))
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if (module.singleton ?? false) == false {
                composeButton {
                    showModuleCompose = true
                }
                .padding(.trailing, 18)
                .padding(.bottom, 18)
            }
        }
    }

    private func moduleItemRow(module: ContentModule, item: JSONValue) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: moduleSymbol(module.icon))
                    .font(.footnote)
                    .foregroundStyle(Theme.accent)
                Text(item.itemTitle)
                    .font(.headline)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            if let subtitle = subtitle(for: item, module: module) {
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Theme.cardBackground, in: RoundedRectangle(cornerRadius: 14))
    }

    private func subtitle(for item: JSONValue, module: ContentModule) -> String? {
        let keys = (module.fields ?? []).map(\.key).filter { $0 != "title" && $0 != "name" }
        let values = keys.compactMap { key -> String? in
            guard let text = item[key]?.stringValue, !text.isEmpty else { return nil }
            return text
        }
        return values.first
    }

    private func emptyState(title: String, subtitle: String, symbol: String) -> some View {
        VStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 34, weight: .light))
                .foregroundStyle(Theme.accent.opacity(0.7))
            Text(title).font(.headline)
            Text(subtitle).font(.footnote).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 54)
    }

    private func composeButton(action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: "plus")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 56, height: 56)
                .background(Theme.accent, in: Circle())
                .shadow(color: Theme.accent.opacity(0.35), radius: 14, y: 8)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("新增")
    }

    // MARK: 滚动与封面

    private func handleScroll(_ value: CGFloat) {
        scrollOffset = value

        // 停止滚动后，大标题做一次轻微回弹放大。
        scrollStopTask?.cancel()
        scrollStopTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 180_000_000)
            guard !Task.isCancelled else { return }
            guard scrollOffset > -80 else { return }
            withAnimation(.spring(response: 0.24, dampingFraction: 0.42)) {
                largeTitleBounce = 1.035
            }
            try? await Task.sleep(nanoseconds: 120_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.34, dampingFraction: 0.6)) {
                largeTitleBounce = 1
            }
        }
    }

    private func loadCoverColor() async {
        guard let url = coverImageURL else {
            withAnimation(.easeInOut(duration: 0.3)) { coverColor = nil }
            return
        }
        let color = await CoverPalette.dominantColor(from: url)
        await MainActor.run {
            withAnimation(.easeInOut(duration: 0.35)) {
                coverColor = color
            }
        }
    }

    /// 顶栏取封面主色：优先取当前模块内容里的第一张图片。
    private var coverImageURL: URL? {
        guard let base = model.server?.url else { return nil }
        if model.activeModuleInfo?.isPost ?? true {
            for post in model.posts.prefix(8) {
                if let url = Self.firstImageURL(in: post.content, base: base) { return url }
            }
            return nil
        }
        let items = model.moduleItems[model.activeModule] ?? []
        for item in items {
            if let url = Self.firstImageURL(in: item.displayText, base: base) { return url }
        }
        return nil
    }

    static func firstImageURL(in text: String?, base: URL) -> URL? {
        guard let text, !text.isEmpty else { return nil }
        let pattern = #"!\[[^\]]*\]\(([^)\s]+)"#
        if let regex = try? NSRegularExpression(pattern: pattern),
           let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
           let range = Range(match.range(at: 1), in: text) {
            return URL(string: String(text[range]), relativeTo: base)?.absoluteURL
        }
        let tagPattern = #"<img[^>]+src=\"([^\"]+)\""#
        if let regex = try? NSRegularExpression(pattern: tagPattern),
           let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
           let range = Range(match.range(at: 1), in: text) {
            return URL(string: String(text[range]), relativeTo: base)?.absoluteURL
        }
        return nil
    }
}

struct ItemBox: Identifiable {
    let id = UUID()
    let module: ContentModule
    let item: JSONValue
}

// MARK: - 文章行

struct PostRow: View {
    let post: Post

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(post.title)
                    .font(.headline)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if post.isHidden {
                    StatusPill(text: "隐藏", color: .orange)
                }
            }
            if !post.summary.isEmpty {
                Text(post.summary)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            HStack(spacing: 8) {
                if let date = post.date, !date.isEmpty {
                    Text(date)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
                ForEach(post.allTags.prefix(3), id: \.self) { tag in
                    TagChip(text: tag)
                }
                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Theme.cardBackground, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Theme.separator.opacity(0.14))
        )
    }
}
