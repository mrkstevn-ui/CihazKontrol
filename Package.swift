// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "CihazKontrol",
    platforms: [
        .macOS(.v14)
    ],
    targets: [
        // Pure logic: parsing device data and turning it into findings. No UI, no processes.
        .target(
            name: "CihazKontrolCore",
            path: "Sources/CihazKontrolCore"
        ),
        .executableTarget(
            name: "CihazKontrol",
            dependencies: ["CihazKontrolCore"],
            path: "Sources/CihazKontrol"
        ),
        .testTarget(
            name: "CihazKontrolCoreTests",
            dependencies: ["CihazKontrolCore"],
            path: "Tests/CihazKontrolCoreTests"
        )
    ]
)
