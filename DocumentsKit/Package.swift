// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "DocumentsKit",
    platforms: [.macOS(.v26)],
    products: [
        .library(name: "DocCore", targets: ["DocCore"]),
        .library(name: "DocStore", targets: ["DocStore"]),
        .library(name: "DocAgent", targets: ["DocAgent"]),
    ],
    dependencies: [
        .package(url: "https://github.com/bee-interactive/agentkit", from: "0.1.0"),
    ],
    targets: [
        .target(name: "DocCore"),
        .target(name: "DocStore", dependencies: ["DocCore"]),
        .target(name: "DocAgent", dependencies: ["DocCore", .product(name: "AgentKit", package: "agentkit")]),
        .testTarget(name: "DocCoreTests", dependencies: ["DocCore"]),
        .testTarget(name: "DocStoreTests", dependencies: ["DocStore", "DocCore"]),
        .testTarget(name: "DocAgentTests", dependencies: ["DocAgent", "DocCore", .product(name: "AgentKit", package: "agentkit")]),
    ]
)
