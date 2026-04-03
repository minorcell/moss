// swift-tools-version: 6.2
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
            ],
            linkerSettings: [
                .linkedLibrary("sqlite3"),
            ]
        ),
        .testTarget(
            name: "mossTests",
            dependencies: ["moss"],
            path: "Tests/mossTests"
        ),
    ]
)
