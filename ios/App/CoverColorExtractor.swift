import SwiftUI
import ImageIO
import CoreGraphics

#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// 封面主色采样：
/// - 缩略到 32×32 后取「顶部区域」平均色，用来决定顶栏文字明暗；
/// - 同时提供整图平均色，列表缩略图、封面渐变兜底使用。
enum CoverPalette {

    /// 整图平均色
    static func dominantColor(from url: URL) async -> Color? {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                continuation.resume(returning: color(from: url, topFraction: 1))
            }
        }
    }

    /// 封面顶部区域主色（用于顶栏文字适配）
    static func topColor(from url: URL) async -> Color? {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                continuation.resume(returning: color(from: url, topFraction: 0.45))
            }
        }
    }

    private static func color(from url: URL, topFraction: CGFloat) -> Color? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 32
        ]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
              let cg = averageColor(of: image, topFraction: topFraction)
        else { return nil }
        return Color(cgColor: cg)
    }

    private static func averageColor(of image: CGImage, topFraction: CGFloat) -> CGColor? {
        let width = 32
        let height = 32
        guard let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        guard let context = CGContext(
            data: &pixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.interpolationQuality = .medium
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))

        let rows = max(1, Int(CGFloat(height) * topFraction))
        var red = 0, green = 0, blue = 0, count = 0
        // CGContext 原点在左下角，顶部区域对应像素数组的最后若干行
        for row in (height - rows)..<height {
            for column in 0..<width {
                let offset = (row * width + column) * 4
                red += Int(pixels[offset])
                green += Int(pixels[offset + 1])
                blue += Int(pixels[offset + 2])
                count += 1
            }
        }
        guard count > 0 else { return nil }
        return CGColor(
            colorSpace: space,
            components: [
                CGFloat(red / count) / 255,
                CGFloat(green / count) / 255,
                CGFloat(blue / count) / 255,
                1
            ]
        )
    }

    /// 相对亮度（0…1）
    static func luminance(of color: Color) -> CGFloat? {
        #if canImport(UIKit)
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        guard UIColor(color).getRed(&red, green: &green, blue: &blue, alpha: &alpha) else { return nil }
        #else
        guard let rgb = NSColor(color).usingColorSpace(.sRGB) else { return nil }
        let red = rgb.redComponent, green = rgb.greenComponent, blue = rgb.blueComponent
        #endif
        func linear(_ value: CGFloat) -> CGFloat {
            value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    /// 按亮度选深色 / 浅色文字
    static func contrastText(on color: Color?, dark: Color = .black, light: Color = .white) -> Color {
        guard let color, let value = luminance(of: color) else { return light }
        return value > 0.5 ? dark : light
    }
}
