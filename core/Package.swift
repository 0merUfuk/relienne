// swift-tools-version: 6.0
import PackageDescription

// "BoardCore" is deliberately neutral: the product's name is still a working name (see Product.swift).
let package = Package(
    name: "BoardCore",
    platforms: [.macOS(.v14)],
    products: [.library(name: "BoardCore", targets: ["BoardCore"])],
    targets: [
        .target(name: "BoardCore"),
        .executableTarget(name: "board-stress", dependencies: ["BoardCore"]),
        .testTarget(name: "BoardCoreTests", dependencies: ["BoardCore"]),
    ]
)
