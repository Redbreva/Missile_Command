// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "MissileCommand",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "MissileCommandCore",
            targets: ["MissileCommandCore"]
        ),
        .executable(
            name: "MissileCommandApp",
            targets: ["MissileCommandApp"]
        )
    ],
    dependencies: [
        .package(url: "https://github.com/Redbreva/BBCGameKit.git", from: "1.3.0"),
    ],
    targets: [
        .target(
            name: "MissileCommandCore",
            dependencies: [.product(name: "BBCHighScores", package: "BBCGameKit")],
            path: "Sources/MissileCommandCore"
        ),
        .executableTarget(
            name: "MissileCommandApp",
            dependencies: [
                "MissileCommandCore",
                .product(name: "BBCController", package: "BBCGameKit"),
                .product(name: "BBCFrame", package: "BBCGameKit"),
                .product(name: "BBCAppShell", package: "BBCGameKit"),
            ],
            path: "Sources/MissileCommandApp",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("Metal"),
                .linkedFramework("MetalKit"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("GameController"),
                .linkedFramework("CoreHaptics")
            ]
        ),
        .testTarget(
            name: "MissileCommandCoreTests",
            dependencies: ["MissileCommandCore"],
            path: "Tests/MissileCommandCoreTests"
        )
    ]
)
