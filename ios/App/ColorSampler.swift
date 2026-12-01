import SwiftUI
import ImageIO
import CoreGraphics

#if os(iOS)
import UIKit
#else
import AppKit
#endif

/// 从封面图提取主色，并据此决定文字用深色还是浅色。
enum CoverPalette {
    /// 用 ImageIO 缩到 1x1 取平均色，避免把整张图读进内存。
    static func dominantColor(from url: URL) async -> Color? {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                continuation.resume(returning: color(from: url))
            }
        }
    }

    private static func color(from url: URL) -> Color? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 1,
        ]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
              let color = averageColor(of: image)
        else { return nil }
        return Color(cgColor: color)
    }

    private static func averageColor(of image: CGImage) -> CGColor? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        var pixel = [UInt8](repeating: 0, count: 4)
        guard let context = CGContext(
            data: &pixel,
            width: 1,
            height: 1,
            bitsPerComponent: 8,
            bytesPerRow: 4,
            space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.interpolationQuality = .medium
        context.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        let red = CGFloat(pixel[0]) / 255
        let green = CGFloat(pixel[1]) / 255
        let blue = CGFloat(pixel[2]) / 255
        return CGColor(colorSpace: space, components: [red, green, blue, 1])
    }

    /// 根据背景亮度选择黑/白文字。
    static func contrastText(on color: Color?) -> Color {
        guard let color, let luminance = luminance(of: color) else { return .primary }
        return luminance > 0.62 ? .black : .white
    }

    private static func luminance(of color: Color) -> CGFloat? {
        #if os(iOS)
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        guard UIColor(color).getRed(&red, green: &green, blue: &blue, alpha: &alpha) else { return nil }
        return 0.2126 * red + 0.7152 * green + 0.0722 * blue
        #else
        guard let rgb = NSColor(color).usingColorSpace(.sRGB) else { return nil }
        return 0.2126 * rgb.redComponent + 0.7152 * rgb.greenComponent + 0.0722 * rgb.blueComponent
        #endif
    }
}
