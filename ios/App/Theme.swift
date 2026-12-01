import SwiftUI

#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

// MARK: - 语义化色彩 / 间距 / 动效

/// 简单博客 的设计系统：高对比、低饱和、语义化。
/// 所有颜色都走动态色，浅色 / 深色模式随系统切换。
enum Theme {

    // MARK: 画布与表面

    /// 全局底层画布：浅色 #F4F5F7，深色 #0B0D11
    static let canvas = adaptive(0xF4F5F7, 0x0B0D11)
    /// 卡片 / 分组 / 浮层表面：浅色纯白，深色 #161920
    static let surface = adaptive(0xFFFFFF, 0x161920)
    /// 二级表面（输入框、代码块、标签底）
    static let surfaceMuted = adaptive(0xF3F4F6, 0x1D212B)
    /// 输入框底色
    static let field = adaptive(0xFFFFFF, 0x1A1E26)
    /// 代码块底色
    static let code = adaptive(0xF6F7F9, 0x12151C)

    /// 细边框：浅色黑 6%，深色白 8%
    static let border = adaptive(0x000000, 0xFFFFFF, lightAlpha: 0.06, darkAlpha: 0.08)
    /// 分割线
    static let separator = adaptive(0x000000, 0xFFFFFF, lightAlpha: 0.06, darkAlpha: 0.08)

    // MARK: 文字层级

    /// 主标题 #111827 / #F3F4F6
    static let textPrimary = adaptive(0x111827, 0xF3F4F6)
    /// 正文 / 摘要 #374151 / #D1D5DB
    static let textSecondary = adaptive(0x374151, 0xD1D5DB)
    /// 次要元数据 #6B7280 / #9CA3AF
    static let textTertiary = adaptive(0x6B7280, 0x9CA3AF)
    /// 占位文字
    static let textPlaceholder = adaptive(0x9CA3AF, 0x6B7280)

    // MARK: 强调色与状态色

    /// 主强调色 #2563EB
    static let accent = adaptive(0x2563EB, 0x3B82F6)
    static let success = adaptive(0x10B981, 0x34D399)
    static let warning = adaptive(0xF59E0B, 0xFBBF24)
    static let danger = adaptive(0xEF4444, 0xF87171)

    // MARK: 兼容旧命名（其他页面仍在用）

    static let pageBackground = canvas
    static let cardBackground = surface
    static let fieldBackground = field
    static let codeBackground = code

    // MARK: 几何

    static let cardRadius: CGFloat = 14
    static let controlRadius: CGFloat = 12
    static let pillRadius: CGFloat = 999

    // MARK: 动效

    /// 统一主弹簧：切换、展开、收起
    static let spring = Animation.spring(response: 0.36, dampingFraction: 0.74, blendDuration: 0.15)
    /// 更快的跟手弹簧
    static let snappy = Animation.spring(response: 0.28, dampingFraction: 0.72, blendDuration: 0.1)
    /// 回弹更明显的小弹簧（下划线拉伸、标题微放大）
    static let bouncy = Animation.spring(response: 0.22, dampingFraction: 0.55, blendDuration: 0.1)

    // MARK: 阴影

    static let cardShadowColor = Color.black.opacity(0.03)
    static let cardShadowRadius: CGFloat = 10
    static let cardShadowY: CGFloat = 3

    // MARK: 构建动态色

    private static func adaptive(_ light: UInt32, _ dark: UInt32, lightAlpha: CGFloat = 1, darkAlpha: CGFloat = 1) -> Color {
        #if canImport(UIKit)
        return Color(UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            let alpha = traits.userInterfaceStyle == .dark ? darkAlpha : lightAlpha
            return UIColor(hex: hex, alpha: alpha)
        })
        #else
        return Color(NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return NSColor(hex: isDark ? dark : light, alpha: isDark ? darkAlpha : lightAlpha)
        })
        #endif
    }
}

// MARK: - 颜色扩展

extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: 1
        )
    }
}

#if canImport(UIKit)
private extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha
        )
    }
}
#else
private extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat) {
        self.init(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha
        )
    }
}
#endif

// MARK: - 卡片容器

extension View {
    /// 标准卡片：白底 / 深色微提亮 + 细边框 + 弥散阴影
    func cardStyle(padding: CGFloat = 16) -> some View {
        self
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                    .fill(Theme.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                    .strokeBorder(Theme.border, lineWidth: 1)
            )
            .shadow(color: Theme.cardShadowColor, radius: Theme.cardShadowRadius, x: 0, y: Theme.cardShadowY)
    }

    /// 只加表面 + 圆角，不带内边距（列表行、缩略图容器用）
    func surfaceStyle(radius: CGFloat = Theme.cardRadius) -> some View {
        self
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(Theme.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(Theme.border, lineWidth: 1)
            )
    }
}

// MARK: - 状态胶囊

enum StatusTone {
    case success, warning, accent, danger, neutral

    var color: Color {
        switch self {
        case .success: return Theme.success
        case .warning: return Theme.warning
        case .accent: return Theme.accent
        case .danger: return Theme.danger
        case .neutral: return Theme.textTertiary
        }
    }
}

struct StatusPill: View {
    let text: String
    var tone: StatusTone = .neutral

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(tone.color)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(tone.color.opacity(0.12), in: Capsule())
    }
}

struct TagChip: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(Theme.textTertiary)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Theme.surfaceMuted, in: Capsule())
    }
}

// MARK: - 提示

struct ErrorBanner: View {
    let message: String

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.circle.fill")
                .foregroundStyle(Theme.danger)
                .font(.system(size: 14, weight: .medium))
            Text(message)
                .font(.system(size: 13))
                .foregroundStyle(Theme.danger)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12)
        .background(Theme.danger.opacity(0.10), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

struct ToastView: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(Theme.textPrimary)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(Capsule().strokeBorder(Theme.border, lineWidth: 1))
            .shadow(color: .black.opacity(0.08), radius: 12, y: 4)
    }
}

// MARK: - 表单控件

struct FormField<Content: View>: View {
    let title: String
    var hint: String?
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Theme.textSecondary)
            content()
                .font(.system(size: 16))
                .foregroundStyle(Theme.textPrimary)
                .padding(.horizontal, 12)
                .padding(.vertical, 11)
                .background(Theme.field, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Theme.border, lineWidth: 1)
                )
            if let hint {
                Text(hint)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textTertiary)
            }
        }
    }
}

struct PrimaryButton: View {
    let title: String
    var systemImage: String?
    var isLoading = false
    var isEnabled = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if isLoading {
                    ProgressView().tint(.white)
                } else if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 15, weight: .semibold))
                }
                Text(title)
                    .font(.system(size: 16, weight: .semibold))
            }
            .frame(maxWidth: .infinity)
            .frame(height: 48)
            .foregroundStyle(.white)
            .background(Theme.accent.opacity(isEnabled ? 1 : 0.4), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled || isLoading)
        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

struct SecondaryButton: View {
    let title: String
    var systemImage: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 15, weight: .medium))
                }
                Text(title)
                    .font(.system(size: 15, weight: .medium))
            }
            .frame(maxWidth: .infinity)
            .frame(height: 46)
            .foregroundStyle(Theme.textPrimary)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Theme.border, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

struct SectionCard<Content: View>: View {
    var title: String?
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let title {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.textTertiary)
                    .textCase(.uppercase)
                    .tracking(0.4)
            }
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle()
    }
}

// MARK: - 页面头部

/// 登录 / 设置页头部：头像 + 标题 + 说明。
struct ScreenHeader: View {
    let title: String
    let subtitle: String
    var avatar: String?

    var body: some View {
        HStack(spacing: 14) {
            AvatarView(text: avatar, size: 52)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(Theme.textPrimary)
                Text(subtitle)
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.textTertiary)
            }
        }
    }
}

// MARK: - 触感

enum Haptics {
    static func tap() {
        #if os(iOS)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        #endif
    }

    static func success() {
        #if os(iOS)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        #endif
    }
}

// MARK: - 模块图标

func moduleSymbol(_ icon: String?) -> String {
    switch (icon ?? "").lowercased() {
    case "book": return "book.closed"
    case "message": return "bubble.left.and.bubble.right"
    case "wrench": return "wrench.and.screwdriver"
    case "activity": return "waveform.path.ecg"
    case "heart": return "heart"
    case "star": return "star"
    case "code": return "chevron.left.forwardslash.chevron.right"
    case "camera": return "camera"
    case "music": return "music.note"
    case "globe": return "globe"
    case "folder": return "folder"
    case "link": return "link"
    case "zap": return "bolt"
    case "coffee": return "cup.and.saucer"
    case "image": return "photo"
    case "home": return "house"
    default: return "square.grid.2x2"
    }
}

// MARK: - 通用 View 扩展

extension View {
    /// 详情页隐藏系统导航栏（iOS）；macOS 类型检查时跳过。
    @ViewBuilder
    func hideNavigationChrome() -> some View {
        #if os(iOS)
        self
            .toolbar(.hidden, for: .navigationBar)
            .navigationBarBackButtonHidden(true)
        #else
        self
        #endif
    }

    /// 标题栏样式只在 iOS 有，macOS 类型检查时直接跳过。
    @ViewBuilder
    func navigationBarTitleDisplayModeInline() -> some View {
        #if os(iOS)
        self.navigationBarTitleDisplayMode(.inline)
        #else
        self
        #endif
    }

    /// iOS 17 的 onChange 双参数版本；统一封装避免各处签名不一致。
    func onChangeCompat<V: Equatable>(of value: V, perform action: @escaping (V) -> Void) -> some View {
        self.onChange(of: value) { _, newValue in action(newValue) }
    }

    @ViewBuilder
    func numericKeyboard() -> some View {
        #if os(iOS)
        self.keyboardType(.numbersAndPunctuation)
        #else
        self
        #endif
    }

    @ViewBuilder
    func decimalKeyboard() -> some View {
        #if os(iOS)
        self.keyboardType(.decimalPad)
        #else
        self
        #endif
    }

    @ViewBuilder
    func urlKeyboard() -> some View {
        #if os(iOS)
        self.keyboardType(.URL)
        #else
        self
        #endif
    }

    @ViewBuilder
    func noAutocapitalization() -> some View {
        #if os(iOS)
        self.textInputAutocapitalization(.never)
        #else
        self
        #endif
    }

    @ViewBuilder
    func otpKeyboard() -> some View {
        #if os(iOS)
        self.keyboardType(.numberPad).textContentType(.oneTimeCode)
        #else
        self
        #endif
    }
}
