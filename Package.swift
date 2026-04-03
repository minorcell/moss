// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "NotchAgent",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .executable(
            name: "NotchAgent",
            targets: ["NotchAgent"]
        ),
    ],
    dependencies: [
        .package(url: "https://github.com/MrKai77/DynamicNotchKit", branch: "main"),
    ],
    targets: [
        .executableTarget(
            name: "NotchAgent",
            dependencies: [
                .product(name: "DynamicNotchKit", package: "DynamicNotchKit"),
            ],
            path: "Sources"
        ),
        .testTarget(
            name: "NotchAgentTests",
            dependencies: ["NotchAgent"],
            path: "Tests/NotchAgentTests"
        ),
    ]
)
