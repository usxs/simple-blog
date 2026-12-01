// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "SimpleBlogKit",
    platforms: [
        .iOS(.v17),
        .macOS(.v14),
    ],
    products: [
        .library(name: "SimpleBlogKit", targets: ["SimpleBlogKit"]),
        .executable(name: "simpleblog-check", targets: ["SimpleBlogCheck"]),
    ],
    targets: [
        .target(name: "SimpleBlogKit"),
        .executableTarget(
            name: "SimpleBlogCheck",
            dependencies: ["SimpleBlogKit"],
            path: "Sources/SimpleBlogCheck"
        ),
        .testTarget(
            name: "SimpleBlogKitTests",
            dependencies: ["SimpleBlogKit"]
        ),
    ]
)
