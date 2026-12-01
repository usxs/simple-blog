import SwiftUI
#if os(iOS)
import UIKit
#else
import AppKit
#endif

enum Theme {
    static let accent = Color(red: 0.851, green: 0.467, blue: 0.341)
    static let accentDeep = Color(red: 0.776, green: 0.361, blue: 0.243)

    #if os(iOS)
    private static func adaptive(_ light: UIColor, _ dark: UIColor) -> Color {
        Color(UIColor { traits in
            traits.userInterfaceStyle == .dark ? dark : light
        })
    }
    #else
    private static func adaptive(_ light: NSColor, _ dark: NSColor) -> Color {
        Color(nsColor: light)
    }
    #endif

    static var pageBackground: Color {
        #if os(iOS)
        adaptive(
            UIColor(red: 0.965, green: 0.949, blue: 0.925, alpha: 1),
            UIColor(red: 0.067, green: 0.063, blue: 0.059, alpha: 1)
        )
        #else
        Color(nsColor: .windowBackgroundColor)
        #endif
    }

    static var cardBackground: Color {
        #if os(iOS)
        adaptive(
            UIColor(red: 1.0, green: 0.996, blue: 0.988, alpha: 1),
            UIColor(red: 0.118, green: 0.114, blue: 0.106, alpha: 1)
        )
        #else
        Color(nsColor: .controlBackgroundColor)
        #endif
    }

    static var fieldBackground: Color {
        #if os(iOS)
        adaptive(
            UIColor(red: 0.949, green: 0.925, blue: 0.890, alpha: 1),
            UIColor(red: 0.157, green: 0.149, blue: 0.137, alpha: 1)
        )
        #else
        Color(nsColor: .textBackgroundColor)
        #endif
    }

    static var codeBackground: Color {
        #if os(iOS)
        adaptive(
            UIColor(red: 0.937, green: 0.914, blue: 0.878, alpha: 1),
            UIColor(red: 0.102, green: 0.098, blue: 0.090, alpha: 1)
        )
        #else
        Color(nsColor: .textBackgroundColor)
        #endif
    }

    static var separator: Color {
        #if os(iOS)
        Color(uiColor: .separator)
        #else
        Color(nsColor: .separatorColor)
        #endif
    }

    static var warmGradient: LinearGradient {
        LinearGradient(
            colors: [Color(red: 0.973, green: 0.769, blue: 0.647), accent, accentDeep],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    static let cornerRadius: CGFloat = 16
}

/// 把后端的模块图标 key 映射成 SF Symbol。
func moduleSymbol(_ key: String?) -> String {
    switch key ?? "" {
    case "home": return "house"
    case "book": return "book.closed"
    case "message": return "text.bubble"
    case "bubble.left.and.bubble.right": return "bubble.left.and.bubble.right"
    case "link": return "link"
    case "wrench": return "wrench.and.screwdriver"
    case "activity": return "waveform.path.ecg"
    case "heart": return "heart"
    case "star": return "star"
    case "code": return "chevron.left.forwardslash.chevron.right"
    case "camera": return "camera"
    case "music": return "music.note"
    case "globe": return "globe"
    case "folder": return "folder"
    case "zap": return "bolt"
    case "coffee": return "cup.and.saucer"
    case "image": return "photo"
    default: return "square.grid.2x2"
    }
}

/// 圆角方块头像，显示站点配置的 avatarText 或站点名首字。
struct AvatarBadge: View {
    let text: String?
    var size: CGFloat = 44
    var monochrome = false

    private var initial: String {
        let raw = (text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return raw.isEmpty ? "简" : String(raw.prefix(2))
    }

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
            .fill(monochrome ? AnyShapeStyle(Color.primary.opacity(0.08)) : AnyShapeStyle(Theme.warmGradient))
            .frame(width: size, height: size)
            .overlay(
                Text(initial)
                    .font(.system(size: size * 0.4, weight: .semibold, design: .rounded))
                    .foregroundStyle(monochrome ? AnyShapeStyle(.primary) : AnyShapeStyle(.white))
            )
            .overlay(
                RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
                    .strokeBorder(Color.white.opacity(monochrome ? 0 : 0.18), lineWidth: 1)
            )
    }
}

struct TagChip: View {
    let text: String
    var tint: Color = Theme.accent

    var body: some View {
        Text(text)
            .font(.caption.weight(.medium))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(tint.opacity(0.13), in: Capsule())
            .foregroundStyle(tint)
    }
}

struct StatusPill: View {
    let text: String
    let color: Color

    var body: some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(color.opacity(0.14), in: Capsule())
            .foregroundStyle(color)
    }
}

struct ErrorBanner: View {
    let message: String

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
            Text(message)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
    }
}

/// 大标题 + 说明的登录/设置页头部。
struct ScreenHeader: View {
    let title: String
    let subtitle: String
    var avatar: String?

    var body: some View {
        HStack(spacing: 14) {
            AvatarBadge(text: avatar, size: 52)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.title2.bold())
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// 带标题的输入框容器。
struct FormField<Content: View>: View {
    let title: String
    var hint: String?
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.subheadline.weight(.semibold))
            content()
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(Theme.fieldBackground, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Theme.separator.opacity(0.35))
                )
            if let hint, !hint.isEmpty {
                Text(hint)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// 主按钮：品牌色实心。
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
                    ProgressView()
                        .tint(.white)
                } else if let systemImage {
                    Image(systemName: systemImage)
                }
                Text(title)
            }
            .font(.body.weight(.semibold))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
        .background(Theme.accent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .opacity(isLoading || !isEnabled ? 0.6 : 1)
        .disabled(isLoading || !isEnabled)
    }
}

/// 次按钮：描边。
struct SecondaryButton: View {
    let title: String
    var systemImage: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let systemImage {
                    Image(systemName: systemImage)
                }
                Text(title)
            }
            .font(.body.weight(.medium))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 13)
        }
        .buttonStyle(.plain)
        .foregroundStyle(Theme.accent)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Theme.accent.opacity(0.45), lineWidth: 1)
        )
    }
}

/// 卡片容器。
struct SectionCard<Content: View>: View {
    var title: String?
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let title {
                Text(title)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)
            }
            content()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.cardBackground, in: RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous)
                .strokeBorder(Theme.separator.opacity(0.18))
        )
    }
}

/// 轻提示。
struct ToastView: View {
    let text: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(Theme.accent)
            Text(text)
                .font(.footnote.weight(.medium))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.regularMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(Theme.separator.opacity(0.2)))
        .shadow(color: .black.opacity(0.12), radius: 12, y: 6)
    }
}

enum Haptics {
    #if os(iOS)
    static func tap() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
    #else
    static func tap() {}
    static func success() {}
    #endif
}

extension View {
    /// `navigationBarTitleDisplayMode` 只在 iOS 存在。
    @ViewBuilder
    func navigationBarTitleDisplayModeInline() -> some View {
        #if os(iOS)
        self.navigationBarTitleDisplayMode(.inline)
        #else
        self
        #endif
    }

    /// 小数键盘只在 iOS 存在。
    @ViewBuilder
    func decimalKeyboard() -> some View {
        #if os(iOS)
        self.keyboardType(.decimalPad)
        #else
        self
        #endif
    }

    /// URL 键盘只在 iOS 存在。
    @ViewBuilder
    func urlKeyboard() -> some View {
        #if os(iOS)
        self.keyboardType(.URL)
        #else
        self
        #endif
    }

    /// 关闭自动首字母大写（仅 iOS 支持该修饰符）。
    @ViewBuilder
    func noAutocapitalization() -> some View {
        #if os(iOS)
        self.textInputAutocapitalization(.never)
        #else
        self
        #endif
    }

    /// 验证码输入（数字键盘 + oneTimeCode）只在 iOS 存在。
    @ViewBuilder
    func otpKeyboard() -> some View {
        #if os(iOS)
        self.keyboardType(.numberPad).textContentType(.oneTimeCode)
        #else
        self
        #endif
    }

    /// 数字键盘只在 iOS 存在。
    @ViewBuilder
    func numericKeyboard() -> some View {
        #if os(iOS)
        self.keyboardType(.numbersAndPunctuation)
        #else
        self
        #endif
    }

    /// iOS 17 的 `.onChange(of:)` 双参数版本在 macOS 14 也可用；这里统一封装。
    @ViewBuilder
    func onChangeCompat<V: Equatable>(of value: V, perform action: @escaping (V) -> Void) -> some View {
        if #available(iOS 17.0, macOS 14.0, *) {
            self.onChange(of: value) { _, newValue in action(newValue) }
        } else {
            self.onChange(of: value, perform: action)
        }
    }
}
