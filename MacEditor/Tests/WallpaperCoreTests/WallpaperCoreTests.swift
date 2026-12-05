import XCTest
import CoreGraphics
@testable import WallpaperCore

final class WallpaperCoreTests: XCTestCase {
    func testBuick2026DefaultsAndCalibrationMigration() throws {
        let preset = BuickEnvisionPlus2026.panelSize
        XCTAssertEqual(preset, try PixelSize(width: 6008, height: 934))
        let empty = BuickEnvisionPlus2026.initialDimensions(width: "", height: "")
        XCTAssertEqual(empty.0, "6008")
        XCTAssertEqual(empty.1, "934")
        let calibrated = BuickEnvisionPlus2026.initialDimensions(width: "1920", height: "720")
        XCTAssertEqual(calibrated.0, "1920")
        XCTAssertEqual(calibrated.1, "720")
        let incomplete = BuickEnvisionPlus2026.initialDimensions(width: "1920", height: "")
        XCTAssertEqual(incomplete.0, "1920")
        XCTAssertEqual(incomplete.1, "")
    }

    func testFullyTransparentPNGAtCustomAndDefaultSizes() throws {
        for size in [try PixelSize(width: 17, height: 9), BuickEnvisionPlus2026.panelSize] {
            let data = try WallpaperCore.transparentPNG(size: size)
            let decoded = try WallpaperCore.decodePNG(data)
            XCTAssertEqual(decoded.width, size.width)
            XCTAssertEqual(decoded.height, size.height)
            let report = try WallpaperCore.alphaReport(decoded)
            XCTAssertEqual(report.minimum, 0)
            XCTAssertEqual(report.maximum, 0)
            XCTAssertEqual(report.transparent, size.width * size.height)
            XCTAssertEqual(report.translucent, 0)
            XCTAssertEqual(report.opaque, 0)
        }
    }

    func testTransparentImageRemainsTransparentAtNight() throws {
        let size = try PixelSize(width: 40, height: 20)
        let image = try WallpaperCore.transparentImage(size: size)
        let night = try WallpaperCore.render(image, size: size, dim: 0.85)
        XCTAssertEqual(try WallpaperCore.alphaReport(night).transparent, 800)
        XCTAssertTrue(try WallpaperCore.alphaMatches(image, night))
    }

    func testDimensionsAndCrop() throws {
        XCTAssertThrowsError(try PixelSize(width: 0, height: 100))
        XCTAssertThrowsError(try PixelSize(width: 8192, height: 8192))
        let r = WallpaperCore.cropRect(imageSize: CGSize(width: 200, height: 100),
                                       targetSize: CGSize(width: 100, height: 100),
                                       center: CGPoint(x: 1, y: 0.5))
        XCTAssertEqual(r, CGRect(x: -100, y: 0, width: 200, height: 100))
    }

    func testPNGRoundTripAndNightKeepAlpha() throws {
        let size = try PixelSize(width: 40, height: 20)
        let image = try WallpaperCore.alphaProbe(size: size)
        let original = try WallpaperCore.alphaReport(image)
        XCTAssertEqual(original.transparent, 200)
        XCTAssertEqual(original.translucent, 400)
        XCTAssertEqual(original.opaque, 200)
        let night = try WallpaperCore.render(image, size: size, dim: 0.45)
        XCTAssertEqual(try WallpaperCore.alphaReport(night), original)
        XCTAssertTrue(try WallpaperCore.alphaMatches(image, night))
        let decoded = try WallpaperCore.decodePNG(WallpaperCore.png(night))
        XCTAssertEqual(decoded.width, 40)
        XCTAssertEqual(decoded.height, 20)
        XCTAssertEqual(try WallpaperCore.alphaReport(decoded), original)
        XCTAssertTrue(try WallpaperCore.alphaMatches(night, decoded))
    }

    func testOpaqueBackgroundAndColorSampling() throws {
        let size = try PixelSize(width: 40, height: 20)
        let probe = try WallpaperCore.alphaProbe(size: size)
        let color = try XCTUnwrap(RGB(hex: "#102030"))
        let filled = try WallpaperCore.render(probe, size: size, background: color)
        XCTAssertEqual(try WallpaperCore.alphaReport(filled).opaque, 800)
        XCTAssertEqual(try WallpaperCore.sample(filled, at: CGPoint(x: 0.1, y: 0.5)), color)
        XCTAssertThrowsError(try WallpaperCore.sample(probe, at: CGPoint(x: 0.1, y: 0.5)))
    }
}
