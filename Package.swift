// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SnapLite",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "SnapLite", targets: ["SnapLite"])
    ],
    targets: [
        .executableTarget(
            name: "SnapLite",
            path: "Sources/SnapLite"
        )
    ]
)
