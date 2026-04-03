// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "moss",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .executable(
            name: "moss",
            targets: ["moss"]
        ),
    ],
    dependencies: [
        .package(url: "https://github.com/MrKai77/DynamicNotchKit", branch: "main"),
    ],
    targets: [
        .executableTarget(
            name: "moss",
            dependencies: [
                .product(name: "DynamicNotchKit", package: "DynamicNotchKit"),
            ],
            path: "Sources",
            resources: [
                .process("Resources"),
            ]
        ),
        .testTarget(
            name: "mossTests",
            dependencies: ["moss"],
            path: "Tests/mossTests"
        ),
    ]
)
