// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "CarCanvasEditor",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "CarCanvasEditor", targets: ["CarCanvasEditor"])],
    targets: [
        .target(name: "WallpaperCore"),
        .executableTarget(name: "CarCanvasEditor", dependencies: ["WallpaperCore"]),
        .testTarget(name: "WallpaperCoreTests", dependencies: ["WallpaperCore"])
    ]
)
