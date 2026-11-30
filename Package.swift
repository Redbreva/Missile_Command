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
    targets: [
        .target(
            name: "MissileCommandCore",
            path: "Sources/MissileCommandCore"
        ),
        .executableTarget(
            name: "MissileCommandApp",
            dependencies: ["MissileCommandCore"],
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
