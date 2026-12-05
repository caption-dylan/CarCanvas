import XCTest
import CoreGraphics
@testable import WallpaperCore

final class WallpaperCoreTests: XCTestCase {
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
