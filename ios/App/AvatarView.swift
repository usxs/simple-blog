import SwiftUI

/// 智能头像：
/// - 有真实头像图片时显示圆形图片（0.5pt 极细半透明内描边）；
/// - 纯文字时按昵称哈希生成低饱和渐变底色，并自动选择深 / 浅文字；
/// - 跟随浅色 / 深色模式。
struct AvatarView: View {
    var text: String?
    var size: CGFloat = 36
    var imageURL: URL?
    var monochrome = false

    private var displayText: String {
        let raw = (text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return "N" }
        let first = String(raw.prefix(1))
        if first.unicodeScalars.first.map({ $0.value > 0x2E80 }) == true {
            return first
        }
        return String(raw.prefix(2)).uppercased()
    }

    private var palette: [Color] {
        if monochrome {
            return [Theme.textTertiary, Theme.textSecondary]
        }
        let hash = Self.hash(displayText)
        let hue1 = Double(hash % 360) / 360
        let hue2 = (hue1 + 0.08).truncatingRemainder(dividingBy: 1)
        return [
            Color(hue: hue1, saturation: 0.34, brightness: 0.74),
            Color(hue: hue2, saturation: 0.42, brightness: 0.62)
        ]
    }

    var body: some View {
        Group {
            if let imageURL {
                AsyncImage(url: imageURL) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else {
                        textAvatar
                    }
                }
            } else {
                textAvatar
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(
            Circle().strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
        )
        .accessibilityLabel(text ?? "头像")
    }

    private var textAvatar: some View {
        ZStack {
            LinearGradient(colors: palette, startPoint: .topLeading, endPoint: .bottomTrailing)
            Text(displayText)
                .font(.system(size: size * 0.38, weight: .semibold, design: .rounded))
                .foregroundStyle(contrastColor)
                .minimumScaleFactor(0.5)
                .lineLimit(1)
        }
    }

    private var contrastColor: Color {
        guard let first = palette.first else { return .white }
        return CoverPalette.contrastText(on: first, dark: .black, light: .white)
    }

    private static func hash(_ value: String) -> Int {
        var hash = 5381
        for scalar in value.unicodeScalars {
            hash = (hash &* 33) &+ Int(scalar.value)
        }
        return abs(hash)
    }
}

/// 兼容旧调用点（设置页、登录页、启动页）。
typealias AvatarBadge = AvatarView
