// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "DockMinimizer",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "DockMinimizer",
            path: "Sources/DockMinimizer"
        )
    ]
)
