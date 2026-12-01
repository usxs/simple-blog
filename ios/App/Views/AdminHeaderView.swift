import SwiftUI
import SimpleBlogKit

// MARK: - 筛选模型

enum PostFilter: String, CaseIterable, Identifiable, Hashable {
    case all, published, draft, pinned, locked

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return "全部"
        case .published: return "已发布"
        case .draft: return "草稿"
        case .pinned: return "置顶"
        case .locked: return "加密"
        }
    }

    func matches(_ post: Post) -> Bool {
        switch self {
        case .all: return true
        case .published: return !post.isHidden
        case .draft: return post.isHidden
        case .pinned: return post.isPinned
        case .locked: return (post.locked ?? false) || (post.enc ?? false)
        }
    }
}

struct WorkbenchStats {
    var total = 0
    var drafts = 0
    var pendingComments = 0
    var pinned = 0
}

// MARK: - 悬浮顶栏

/// 毛玻璃悬浮顶栏：大标题收缩后显示紧凑标题；搜索图标形变展开；内容从下方穿透。
struct AdminTopBar: View {
    let siteName: String
    let avatarText: String?
    let collapseProgress: CGFloat
    @Binding var isSearching: Bool
    @Binding var searchText: String
    let onAvatar: () -> Void
    let onCompose: () -> Void
    var pageTitle: String = "文章"
    var searchPlaceholder: String = "搜索文章标题、标签或摘要"
    var showsSearch: Bool = true
    var showsCompose: Bool = true

    @FocusState private var searchFocused: Bool
    @Namespace private var searchNamespace

    var body: some View {
        HStack(spacing: 10) {
            if isSearching {
                searchField
                    .transition(.asymmetric(
                        insertion: .scale(scale: 0.85, anchor: .trailing).combined(with: .opacity),
                        removal: .scale(scale: 0.9, anchor: .trailing).combined(with: .opacity)
                    ))
                Button("取消") {
                    withAnimation(Theme.spring) {
                        isSearching = false
                        searchText = ""
                        searchFocused = false
                    }
                }
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(Theme.accent)
                .buttonStyle(.plain)
            } else {
                Button(action: onAvatar) {
                    AvatarView(text: avatarText ?? siteName, size: 30)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("账号与站点设置")

                Text(pageTitle)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .opacity(Double(collapseProgress))
                    .frame(maxWidth: .infinity, alignment: .center)

                if showsSearch {
                Button {
                    withAnimation(Theme.spring) {
                        isSearching = true
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                        searchFocused = true
                    }
                } label: {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(Theme.textSecondary)
                        .frame(width: 36, height: 36)
                        .background(Theme.surface.opacity(0.65), in: Circle())
                        .matchedGeometryEffect(id: "search", in: searchNamespace)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("搜索")
                }

                if showsCompose {
                Button(action: onCompose) {
                    Image(systemName: "plus")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 34, height: 34)
                        .background(Theme.accent, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("新建")
                }
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 52)
        .background(
            ZStack {
                Rectangle().fill(.ultraThinMaterial)
                Rectangle().fill(Theme.canvas.opacity(0.55))
            }
            .opacity(0.25 + 0.75 * Double(min(max(collapseProgress, 0), 1)))
            .ignoresSafeArea(edges: .top)
        )
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Theme.border)
                .frame(height: 0.5)
                .opacity(Double(collapseProgress))
        }
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Theme.textTertiary)
            TextField(searchPlaceholder, text: $searchText)
                .font(.system(size: 15))
                .foregroundStyle(Theme.textPrimary)
                .focused($searchFocused)
                .submitLabel(.search)
                .autocorrectionDisabled()
        }
        .padding(.horizontal, 12)
        .frame(height: 36)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Theme.border, lineWidth: 1)
        )
        .matchedGeometryEffect(id: "search", in: searchNamespace)
    }
}

// MARK: - 页头内容（随列表一起滚动）

/// 大标题、指标概览条、筛选 Tab（双弹簧下划线 + 两端渐变遮罩）、标签行。
struct AdminHeaderContent: View {
    let siteName: String
    let subtitle: String
    let stats: WorkbenchStats
    let offset: CGFloat
    let titlePulse: CGFloat
    let filters: [PostFilter]
    @Binding var selectedFilter: PostFilter
    let tags: [String]
    @Binding var selectedTag: String?

    @State private var underline: CGRect = .zero
    @State private var tabFrames: [String: CGRect] = [:]
    @State private var tabScrollOffset: CGFloat = 0
    @State private var tabContentWidth: CGFloat = 0
    @State private var tabViewportWidth: CGFloat = 0

    private var pull: CGFloat { max(0, offset) }
    private var titleScale: CGFloat {
        min(1.06, 1 + pull / 900) * titlePulse
    }
    private var collapse: CGFloat {
        min(1, max(0, -offset / 110))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                Text("文章")
                    .font(.system(size: 34, weight: .bold, design: .default))
                    .foregroundStyle(Theme.textPrimary)
                    .scaleEffect(titleScale, anchor: .bottomLeading)
                    .opacity(1 - Double(collapse))
                Text(subtitle.isEmpty ? "安静地写，慢慢来。" : subtitle)
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.textTertiary)
                    .opacity(1 - Double(collapse))
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 14)

            statsStrip
                .padding(.horizontal, 20)
                .padding(.bottom, 16)
                .opacity(1 - Double(collapse) * 0.85)

            filterBar
                .padding(.bottom, 8)

            if !tags.isEmpty {
                tagRow
                    .padding(.bottom, 10)
            }
        }
        .background(Theme.canvas)
        .onChangeCompat(of: selectedFilter) { _ in
            moveUnderline()
        }
        .onChangeCompat(of: tabFrames) { _ in
            moveUnderline(animated: false)
        }
    }

    // MARK: 指标条

    private var statsStrip: some View {
        HStack(spacing: 0) {
            statItem("\(stats.total)", "文章")
            divider
            statItem("\(stats.drafts)", "草稿")
            divider
            statItem("\(stats.pendingComments)", "待审")
            divider
            statItem("\(stats.pinned)", "置顶")
        }
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .surfaceStyle(radius: 12)
    }

    private var divider: some View {
        Rectangle()
            .fill(Theme.border)
            .frame(width: 0.5, height: 22)
    }

    private func statItem(_ value: String, _ label: String) -> some View {
        VStack(spacing: 3) {
            Text(value)
                .font(.system(size: 17, weight: .semibold, design: .rounded))
                .foregroundStyle(Theme.textPrimary)
                .contentTransition(.numericText())
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(Theme.textTertiary)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: 筛选 Tab

    private var filterBar: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 20) {
                    ForEach(filters) { filter in
                        tabButton(filter)
                    }
                }
                .padding(.horizontal, 20)
                .background(
                    GeometryReader { geo in
                        Color.clear.preference(key: TabScrollKey.self, value: TabScrollInfo(
                            offset: geo.frame(in: .named("homeTabs")).minX,
                            contentWidth: geo.size.width
                        ))
                    }
                )
            }
            .coordinateSpace(name: "homeTabs")
            .background(
                GeometryReader { geo in
                    Color.clear
                        .onAppear { tabViewportWidth = geo.size.width }
                        .onChangeCompat(of: geo.size.width) { tabViewportWidth = $0 }
                }
            )
            .overlay(alignment: .bottomLeading) {
                Capsule()
                    .fill(Theme.accent)
                    .frame(width: max(underline.width, 0), height: 3)
                    .offset(x: underline.minX, y: -2)
                    .opacity(underline.width > 0 ? 1 : 0)
                    .animation(nil, value: underline)
            }
            .onPreferenceChange(TabScrollKey.self) { info in
                tabScrollOffset = info.offset
                tabContentWidth = info.contentWidth
            }
            .mask(tabMask)
            .onChangeCompat(of: selectedFilter) { filter in
                withAnimation(Theme.spring) {
                    proxy.scrollTo(filter.id, anchor: .center)
                }
            }
            .onAppear { moveUnderline(animated: false) }
        }
        .frame(height: 40)
    }

    private func tabButton(_ filter: PostFilter) -> some View {
        Button {
            guard selectedFilter != filter else { return }
            Haptics.tap()
            withAnimation(Theme.spring) {
                selectedFilter = filter
            }
        } label: {
            Text(filter.title)
                .font(.system(size: 15, weight: selectedFilter == filter ? .semibold : .regular))
                .foregroundStyle(selectedFilter == filter ? Theme.textPrimary : Theme.textTertiary)
                .padding(.vertical, 9)
                .background(
                    GeometryReader { geo in
                        Color.clear.preference(
                            key: TabFrameKey.self,
                            value: [filter.id: geo.frame(in: .named("homeTabs"))]
                        )
                    }
                )
        }
        .buttonStyle(.plain)
        .id(filter.id)
    }

    private var tabMask: some View {
        HStack(spacing: 0) {
            LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing)
                .frame(width: 22)
                .opacity(isTabAtStart ? 0 : 1)
            Rectangle().fill(.black)
            LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                .frame(width: 22)
                .opacity(isTabAtEnd ? 0 : 1)
        }
        .animation(.easeInOut(duration: 0.18), value: isTabAtStart)
        .animation(.easeInOut(duration: 0.18), value: isTabAtEnd)
    }

    /// 首个筛选标签是否还贴在左边（含 20pt 内边距）：贴边时左侧不再压一层渐变，
    /// 避免「全部」被遮罩盖掉半截。
    private var isTabAtStart: Bool {
        guard !tabFrames.isEmpty else { return true }
        let firstMinX = tabFrames.values.map(\.minX).min() ?? 0
        return firstMinX >= 12
    }

    private var isTabAtEnd: Bool {
        guard !tabFrames.isEmpty, tabViewportWidth > 0 else { return true }
        guard let lastMaxX = tabFrames.values.map(\.maxX).max() else { return true }
        return lastMaxX <= tabViewportWidth - 12
    }

    private func moveUnderline(animated: Bool = true) {
        guard let target = tabFrames[selectedFilter.id] else { return }
        let old = underline
        guard old != target else { return }
        let stretched = CGRect(
            x: target.midX - max(target.width, old.width) * 0.68,
            y: target.minY,
            width: max(target.width, old.width) * 1.36,
            height: 3
        )
        if animated {
            withAnimation(Theme.spring) { underline = stretched }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                withAnimation(Theme.bouncy) { underline = target }
            }
        } else {
            underline = target
        }
    }

    // MARK: 标签行

    private var tagRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                tagChip(title: "标签", value: nil)
                ForEach(tags, id: \.self) { tag in
                    tagChip(title: tag, value: tag)
                }
            }
            .padding(.horizontal, 20)
        }
    }

    private func tagChip(title: String, value: String?) -> some View {
        let selected = selectedTag == value
        return Button {
            withAnimation(Theme.snappy) { selectedTag = value }
            Haptics.tap()
        } label: {
            Text(title)
                .font(.system(size: 12, weight: selected ? .semibold : .regular))
                .foregroundStyle(selected ? Theme.accent : Theme.textTertiary)
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(
                    selected ? Theme.accent.opacity(0.12) : Theme.surfaceMuted,
                    in: Capsule()
                )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - PreferenceKey

private struct TabFrameKey: PreferenceKey {
    static var defaultValue: [String: CGRect] = [:]
    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue()) { _, new in new }
    }
}

private struct TabScrollInfo: Equatable {
    var offset: CGFloat
    var contentWidth: CGFloat
}

private struct TabScrollKey: PreferenceKey {
    static var defaultValue = TabScrollInfo(offset: 0, contentWidth: 0)
    static func reduce(value: inout TabScrollInfo, nextValue: () -> TabScrollInfo) {
        value = nextValue()
    }
}
