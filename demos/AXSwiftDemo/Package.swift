// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "AXSwiftDemo",
    platforms: [.macOS(.v13)],
    dependencies: [
        // 添加 AXSwift 依赖
        .package(url: "https://github.com/tmandry/AXSwift", from: "0.3.0")
    ],
    targets: [
        .executableTarget(
            name: "AXSwiftDemo",
            dependencies: ["AXSwift"],
            path: "."
        )
    ]
)