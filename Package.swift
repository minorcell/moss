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
        .package(url: "https://github.com/MrKai77/DynamicNotchKit", revision: "cd0b3e52d537db115ad3a9d89601f20e0bee8d27"),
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
