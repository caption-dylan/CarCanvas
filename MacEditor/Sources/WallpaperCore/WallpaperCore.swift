import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

public enum WallpaperError: LocalizedError {
    case invalidSize, unreadableImage, renderFailed, encodeFailed, transparentSample
    public var errorDescription: String? {
        switch self {
        case .invalidSize: return "无效尺寸：最大边长 8192 像素，总像素不超过 3200 万。"
        case .unreadableImage: return "无法读取图片。"
        case .renderFailed: return "无法生成壁纸。"
        case .encodeFailed: return "PNG 编码失败。"
        case .transparentSample: return "取色区域包含透明像素，请选择不透明背景。"
        }
    }
}

public struct PixelSize: Equatable, Sendable {
    public let width: Int
    public let height: Int
    public init(width: Int, height: Int) throws {
        guard (1...8192).contains(width), (1...8192).contains(height),
              width * height <= 32_000_000 else { throw WallpaperError.invalidSize }
        self.width = width
        self.height = height
    }
    public var cgSize: CGSize { CGSize(width: width, height: height) }
    public func preview(maxEdge: Int = 1000) throws -> PixelSize {
        let scale = min(1, Double(max(1, maxEdge)) / Double(max(width, height)))
        return try PixelSize(width: max(1, Int(Double(width) * scale)),
                             height: max(1, Int(Double(height) * scale)))
    }
}

/// Published physical panel geometry, not a measured CarPlay cache size.
public enum BuickEnvisionPlus2026 {
    public static let modelName = "别克昂科威 Plus 2026 款"
    public static let displayName = "EYEMAX 30 英寸 6K 弧面屏"
    public static let panelWidth = 6008
    public static let panelHeight = 934
    public static let infotainmentVersion = "V5.0"

    public static var panelSize: PixelSize {
        // Constants are within PixelSize limits.
        try! PixelSize(width: panelWidth, height: panelHeight)
    }

    public static func initialDimensions(width: String, height: String) -> (String, String) {
        // Migrate only the old unconfigured state; preserve custom calibrations.
        if width.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            height.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return (String(panelWidth), String(panelHeight))
        }
        return (width, height)
    }
}

public struct RGB: Equatable, Sendable {
    public let red: UInt8
    public let green: UInt8
    public let blue: UInt8
    public init(red: UInt8, green: UInt8, blue: UInt8) {
        self.red = red; self.green = green; self.blue = blue
    }
    public init?(hex: String) {
        let clean = hex.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "#", with: "")
        guard clean.count == 6, let value = UInt32(clean, radix: 16) else { return nil }
        self.init(red: UInt8((value >> 16) & 255), green: UInt8((value >> 8) & 255),
                  blue: UInt8(value & 255))
    }
    public var hex: String { String(format: "#%02X%02X%02X", Int(red), Int(green), Int(blue)) }
    public var cgColor: CGColor {
        CGColor(srgbRed: CGFloat(red) / 255, green: CGFloat(green) / 255,
                blue: CGFloat(blue) / 255, alpha: 1)
    }
}

public struct AlphaReport: Equatable {
    public let minimum: UInt8
    public let maximum: UInt8
    public let transparent: Int
    public let translucent: Int
    public let opaque: Int
}

public enum WallpaperCore {
    private static let space = CGColorSpace(name: CGColorSpace.sRGB)!
    private static let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue
        | CGBitmapInfo.byteOrder32Big.rawValue

    public static func load(_ url: URL) throws -> CGImage {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 8192,
                kCGImageSourceShouldCacheImmediately: true
              ] as CFDictionary) else { throw WallpaperError.unreadableImage }
        return image
    }

    // Center is normalized in the source's top-left coordinate space.
    public static func cropRect(imageSize: CGSize, targetSize: CGSize, center: CGPoint) -> CGRect {
        let scale = max(targetSize.width / imageSize.width, targetSize.height / imageSize.height)
        let w = imageSize.width * scale, h = imageSize.height * scale
        let x = min(0, max(targetSize.width - w, targetSize.width / 2 - center.x * w))
        let y = min(0, max(targetSize.height - h, targetSize.height / 2 - (1 - center.y) * h))
        return CGRect(x: x, y: y, width: w, height: h)
    }

    public static func render(_ image: CGImage, size: PixelSize,
                              center: CGPoint = CGPoint(x: 0.5, y: 0.5),
                              dim: Double = 0, background: RGB? = nil) throws -> CGImage {
        guard center.x.isFinite, center.y.isFinite, dim.isFinite,
              let context = CGContext(data: nil, width: size.width, height: size.height,
                                      bitsPerComponent: 8, bytesPerRow: size.width * 4,
                                      space: space, bitmapInfo: bitmapInfo) else { throw WallpaperError.renderFailed }
        let bounds = CGRect(origin: .zero, size: size.cgSize)
        context.clear(bounds)
        context.interpolationQuality = .high
        context.draw(image, in: cropRect(imageSize: CGSize(width: image.width, height: image.height),
                                         targetSize: size.cgSize, center: center))
        // sourceAtop darkens RGB but keeps the destination's alpha unchanged.
        if dim > 0 {
            context.setBlendMode(.sourceAtop)
            context.setFillColor(CGColor(gray: 0, alpha: CGFloat(min(1, dim))))
            context.fill(bounds)
        }
        if let background {
            context.setBlendMode(.destinationOver)
            context.setFillColor(background.cgColor)
            context.fill(bounds)
        }
        guard let result = context.makeImage() else { throw WallpaperError.renderFailed }
        return result
    }

    // Sample a small patch around a normalized top-left point, not the entire photo.
    public static func sample(_ image: CGImage, at point: CGPoint) throws -> RGB {
        guard point.x.isFinite, point.y.isFinite else { throw WallpaperError.renderFailed }
        let x = min(image.width - 1, max(0, Int(min(1, max(0, point.x)) * CGFloat(image.width))))
        let y = min(image.height - 1, max(0, Int(min(1, max(0, point.y)) * CGFloat(image.height))))
        let patch = CGRect(x: max(0, x - 2), y: max(0, y - 2),
                           width: min(image.width, x + 3) - max(0, x - 2),
                           height: min(image.height, y + 3) - max(0, y - 2))
        guard let cropped = image.cropping(to: patch) else { throw WallpaperError.renderFailed }
        let bytes = try rgba(cropped)
        var r = 0, g = 0, b = 0
        for i in stride(from: 0, to: bytes.count, by: 4) {
            guard bytes[i + 3] == 255 else { throw WallpaperError.transparentSample }
            r += Int(bytes[i]); g += Int(bytes[i + 1]); b += Int(bytes[i + 2])
        }
        let n = bytes.count / 4
        return RGB(red: UInt8(r / n), green: UInt8(g / n), blue: UInt8(b / n))
    }

    private static func rgba(_ image: CGImage) throws -> [UInt8] {
        guard image.width > 0, image.height > 0, image.width <= 8192, image.height <= 8192,
              image.width * image.height <= 32_000_000 else { throw WallpaperError.invalidSize }
        var bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let ok = bytes.withUnsafeMutableBytes { raw -> Bool in
            guard let c = CGContext(data: raw.baseAddress, width: image.width, height: image.height,
                                    bitsPerComponent: 8, bytesPerRow: image.width * 4,
                                    space: space, bitmapInfo: bitmapInfo) else { return false }
            c.setBlendMode(.copy)
            c.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            return true
        }
        guard ok else { throw WallpaperError.renderFailed }
        return bytes
    }

    public static func alphaReport(_ image: CGImage) throws -> AlphaReport {
        let bytes = try rgba(image)
        var low: UInt8 = 255, high: UInt8 = 0
        var transparent = 0, translucent = 0, opaque = 0
        for i in stride(from: 3, to: bytes.count, by: 4) {
            let a = bytes[i]
            low = min(low, a); high = max(high, a)
            if a == 0 { transparent += 1 }
            else if a == 255 { opaque += 1 }
            else { translucent += 1 }
        }
        return AlphaReport(minimum: low, maximum: high, transparent: transparent,
                           translucent: translucent, opaque: opaque)
    }

    /// Compare every alpha sample, not just a histogram of transparency.
    public static func alphaMatches(_ first: CGImage, _ second: CGImage) throws -> Bool {
        guard first.width == second.width, first.height == second.height else { return false }
        let a = try rgba(first), b = try rgba(second)
        return stride(from: 3, to: a.count, by: 4).allSatisfy { a[$0] == b[$0] }
    }

    public static func png(_ image: CGImage) throws -> Data {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data as CFMutableData, UTType.png.identifier as CFString, 1, nil)
        else { throw WallpaperError.encodeFailed }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw WallpaperError.encodeFailed }
        return data as Data
    }

    public static func decodePNG(_ data: Data) throws -> CGImage {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let result = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else { throw WallpaperError.unreadableImage }
        return result
    }

    /// Generate a completely transparent RGBA image at the requested pixel size.
    public static func transparentImage(size: PixelSize) throws -> CGImage {
        guard let c = CGContext(data: nil, width: size.width, height: size.height,
                                bitsPerComponent: 8, bytesPerRow: size.width * 4,
                                space: space, bitmapInfo: bitmapInfo) else { throw WallpaperError.renderFailed }
        c.clear(CGRect(origin: .zero, size: size.cgSize))
        guard let image = c.makeImage() else { throw WallpaperError.renderFailed }
        return image
    }

    /// Encode and verify the dimensions and every alpha sample before saving.
    public static func checkedPNG(_ image: CGImage, size: PixelSize) throws -> Data {
        guard image.width == size.width, image.height == size.height else { throw WallpaperError.invalidSize }
        let data = try png(image)
        let decoded = try decodePNG(data)
        guard decoded.width == size.width, decoded.height == size.height,
              try alphaMatches(decoded, image) else { throw WallpaperError.encodeFailed }
        return data
    }

    /// Independent of imported images, color sampling, flattening or night dimming.
    public static func transparentPNG(size: PixelSize) throws -> Data {
        let data = try checkedPNG(transparentImage(size: size), size: size)
        let report = try alphaReport(decodePNG(data))
        guard report.minimum == 0, report.maximum == 0,
              report.transparent == size.width * size.height else { throw WallpaperError.encodeFailed }
        return data
    }

    public static func alphaProbe(size: PixelSize) throws -> CGImage {
        guard let c = CGContext(data: nil, width: size.width, height: size.height,
                                bitsPerComponent: 8, bytesPerRow: size.width * 4,
                                space: space, bitmapInfo: bitmapInfo) else { throw WallpaperError.renderFailed }
        c.clear(CGRect(origin: .zero, size: size.cgSize))
        c.setBlendMode(.copy)
        for (i, alpha) in [0.0, 0.25, 0.5, 1.0].enumerated() {
            let start = size.width * i / 4, end = size.width * (i + 1) / 4
            c.setFillColor(CGColor(srgbRed: 0.15, green: 0.65, blue: 0.95, alpha: CGFloat(alpha)))
            c.fill(CGRect(x: start, y: 0, width: end - start, height: size.height))
        }
        guard let image = c.makeImage() else { throw WallpaperError.renderFailed }
        return image
    }
}
