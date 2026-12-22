// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "JCB_Digger",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "JCBDiggerCore", targets: ["JCBDiggerCore"]),
        .executable(name: "JCBDiggerApp", targets: ["JCBDiggerApp"]),
    ],
    dependencies: [
        .package(url: "https://github.com/Redbreva/BBCGameKit.git", from: "1.1.1"),
    ],
    targets: [
        .target(
            name: "JCBDiggerCore",
            dependencies: [
                .product(name: "BBCHighScores", package: "BBCGameKit"),
            ],
            path: "Sources/JCBDiggerCore"
        ),
        .executableTarget(
            name: "JCBDiggerApp",
            dependencies: [
                "JCBDiggerCore",
                .product(name: "BBCController", package: "BBCGameKit"),
                .product(name: "BBCFrame", package: "BBCGameKit"),
                .product(name: "BBCIconMask", package: "BBCGameKit"),
                .product(name: "BBCAppShell", package: "BBCGameKit"),
            ],
            path: "Sources/JCBDiggerApp",
            resources: [
                .copy("Resources/HiRes"),
                .copy("Resources/Icon"),
            ]
        ),
        .testTarget(
            name: "JCBDiggerCoreTests",
            dependencies: [
                "JCBDiggerCore",
                .product(name: "BBCController", package: "BBCGameKit"),
            ],
            path: "Tests/JCBDiggerCoreTests"
        ),
    ]
)
