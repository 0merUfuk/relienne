// swift-tools-version: 6.0
import PackageDescription

// "BoardCore" is deliberately neutral: the product's name is still a working name (see Product.swift).
let package = Package(
    name: "BoardCore",
    platforms: [.macOS(.v14)],
    products: [.library(name: "BoardCore", targets: ["BoardCore"]), .library(name: "BoardImport", targets: ["BoardImport"])],
    targets: [
        .target(name: "BoardCore"),
        .target(name: "BoardImport", dependencies: ["BoardCore"]),
        .executableTarget(name: "board-stress", dependencies: ["BoardCore", "BoardImport"]),
        .testTarget(name: "BoardCoreTests", dependencies: ["BoardCore"]),
        .testTarget(name: "BoardImportTests", dependencies: ["BoardImport"]),
    ]
)
