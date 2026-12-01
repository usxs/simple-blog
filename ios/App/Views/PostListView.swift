import SwiftUI
import SimpleBlogKit

// MARK: - 左滑操作行

struct SwipeAction {
    let title: String
    let systemImage: String
    let tint: Color
    let action: () -> Void
}

/// 卡片式左滑操作：内容跟手拖动，松手吸附；点按空白处收起。
struct SwipeActionRow<Content: View>: View {
    let actions: [SwipeAction]
    let onTap: () -> Void
    @ViewBuilder let content: () -> Content

    @State private var offset: CGFloat = 0
    @State private var isOpen = false

    private var actionsWidth: CGFloat { CGFloat(actions.count) * 68 }

    var body: some View {
        ZStack(alignment: .trailing) {
            HStack(spacing: 4) {
                ForEach(Array(actions.enumerated()), id: \.offset) { _, action in
                    Button {
                        close()
                        action.action()
                    } label: {
                        VStack(spacing: 5) {
                            Image(systemName: action.systemImage)
                                .font(.system(size: 16, weight: .semibold))
                            Text(action.title)
                                .font(.system(size: 11, weight: .medium))
                        }
                        .foregroundStyle(.white)
                        .frame(width: 64, height: 64)
                        .background(action.tint, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.trailing, 20)
            .opacity(offset < -8 ? 1 : 0)

            content()
                .background(Theme.canvas)
                .offset(x: offset)
                .simultaneousGesture(
                    DragGesture(minimumDistance: 12)
                        .onChanged { value in
                            guard abs(value.translation.width) > abs(value.translation.height) else { return }
                            let base = isOpen ? -actionsWidth : 0
                            offset = min(0, max(-actionsWidth - 12, base + value.translation.width))
                        }
                        .onEnded { value in
                            guard abs(value.translation.width) > abs(value.translation.height) else {
                                snap()
                                return
                            }
                            let predicted = offset + value.predictedEndTranslation.width * 0.15
                            if predicted < -actionsWidth * 0.45 {
                                open()
                            } else {
                                close()
                            }
                        }
                )
                .onTapGesture {
                    if isOpen { close() } else { onTap() }
                }
        }
        .clipped()
        .animation(Theme.snappy, value: offset)
    }

    private func open() {
        isOpen = true
        offset = -actionsWidth
    }

    private func close() {
        isOpen = false
        offset = 0
    }

    private func snap() {
        offset = isOpen ? -actionsWidth : 0
    }
}

// MARK: - 文章列表

struct PostListView: View {
    let posts: [Post]
    let baseURL: URL?
    let isLoading: Bool
    let onOpen: (Post) -> Void
    let onPin: (Post) -> Void
    let onToggleHidden: (Post) -> Void
    let onDelete: (Post) -> Void

    var body: some View {
        LazyVStack(spacing: 0) {
            if posts.isEmpty && !isLoading {
                emptyState
            } else {
                ForEach(posts) { post in
                    SwipeActionRow(actions: actions(for: post), onTap: { onOpen(post) }) {
                        PostCard(post: post, coverURL: coverURL(of: post), baseURL: baseURL)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 5)
                }
            }
            Color.clear.frame(height: 96)
        }
        .padding(.top, 4)
    }

    private func actions(for post: Post) -> [SwipeAction] {
        [
            SwipeAction(
                title: post.isPinned ? "取消置顶" : "置顶",
                systemImage: post.isPinned ? "pin.slash" : "pin",
                tint: Theme.accent
            ) { onPin(post) },
            SwipeAction(
                title: post.isHidden ? "发布" : "隐藏",
                systemImage: post.isHidden ? "eye" : "eye.slash",
                tint: Theme.warning
            ) { onToggleHidden(post) },
            SwipeAction(title: "删除", systemImage: "trash", tint: Theme.danger) {
                onDelete(post)
            }
        ]
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "text.alignleft")
                .font(.system(size: 34, weight: .light))
                .foregroundStyle(Theme.textTertiary)
            Text("这里还没有文章")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(Theme.textSecondary)
            Text("点右上角的 +，写下第一篇。")
                .font(.system(size: 13))
                .foregroundStyle(Theme.textTertiary)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 80)
    }

    private func coverURL(of post: Post) -> URL? {
        guard let content = post.content, let baseURL else { return nil }
        return MarkdownMedia.firstImageURL(in: content, baseURL: baseURL)
    }
}

// MARK: - 文章卡片

struct PostCard: View {
    let post: Post
    let coverURL: URL?
    let baseURL: URL?

    private var statusTone: StatusTone {
        if post.isHidden { return .warning }
        return .success
    }

    private var statusText: String {
        if post.isHidden { return "草稿" }
        return "已发布"
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            if let coverURL {
                AsyncImage(url: coverURL) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else {
                        Rectangle().fill(Theme.surfaceMuted)
                    }
                }
                .frame(width: 64, height: 64)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            VStack(alignment: .leading, spacing: 7) {
                Text(post.title.isEmpty ? "无标题" : post.title)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)

                HStack(spacing: 6) {
                    StatusPill(text: statusText, tone: statusTone)
                    if post.isPinned {
                        StatusPill(text: "置顶", tone: .accent)
                    }
                    if post.locked ?? false {
                        StatusPill(text: "加密", tone: .danger)
                    }
                    ForEach(post.allTags.prefix(2), id: \.self) { tag in
                        TagChip(text: tag)
                    }
                    Spacer(minLength: 0)
                }

                HStack(spacing: 6) {
                    Text(metaText)
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.textTertiary)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.textTertiary.opacity(0.6))
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surfaceStyle()
        .contentShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
    }

    private var metaText: String {
        var parts: [String] = []
        if let date = post.date, !date.isEmpty {
            parts.append(Self.formatted(date: date))
        }
        if let count = post.content?.count, count > 0 {
            parts.append("\(count) 字")
        }
        if post.locked ?? false {
            parts.append("已加密")
        }
        return parts.joined(separator: " · ")
    }

    static func formatted(date: String) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.locale = Locale(identifier: "zh_CN")
        if let parsed = formatter.date(from: String(date.prefix(10))) {
            formatter.dateFormat = "M 月 d 日"
            return formatter.string(from: parsed)
        }
        return date
    }
}

// MARK: - Markdown 图片地址

enum MarkdownMedia {
    /// 取正文里的第一张图片地址（Markdown 或 <img>），并解析成绝对地址。
    static func firstImageURL(in markdown: String, baseURL: URL) -> URL? {
        let patterns = [
            #"!\[[^\]]*\]\(([^)\s]+)"#,
            #"<img[^>]+src=\"([^\"]+)\""#
        ]
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else { continue }
            let range = NSRange(markdown.startIndex..<markdown.endIndex, in: markdown)
            guard let match = regex.firstMatch(in: markdown, options: [], range: range),
                  match.numberOfRanges > 1,
                  let captured = Range(match.range(at: 1), in: markdown)
            else { continue }
            let raw = String(markdown[captured])
            if raw.hasPrefix("http://") || raw.hasPrefix("https://") {
                return URL(string: raw)
            }
            return URL(string: raw, relativeTo: baseURL)?.absoluteURL
        }
        return nil
    }
}
