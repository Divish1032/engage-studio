// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "EngageStudio",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "EngageStudio", targets: ["EngageStudio"])
    ],
    targets: [
        .executableTarget(
            name: "EngageStudio",
            path: "Sources/EngageStudio"
        ),
        .testTarget(
            name: "EngageStudioTests",
            dependencies: ["EngageStudio"],
            path: "Tests/EngageStudioTests"
        )
    ]
)
