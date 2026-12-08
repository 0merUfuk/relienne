// swift-tools-version: 6.0
import PackageDescription

// "BoardCore" is deliberately neutral: the product's name is still a working name (see Product.swift).
let package = Package(
    name: "BoardCore",
    platforms: [.macOS(.v14)],
    products: [.library(name: "BoardCore", targets: ["BoardCore"]), .library(name: "BoardImport", targets: ["BoardImport"]),
               .executable(name: "canvas", targets: ["canvas"])],
    targets: [
        .target(name: "BoardCore"),
        .target(name: "BoardImport", dependencies: ["BoardCore"]),
        // The command agents use. Its logic is a library so it can be tested without starting processes.
        .target(name: "BoardCommands", dependencies: ["BoardCore", "BoardImport"]),
        .executableTarget(name: "canvas", dependencies: ["BoardCommands"]),
        .executableTarget(name: "board-stress", dependencies: ["BoardCore", "BoardImport"]),
        .testTarget(name: "BoardCoreTests", dependencies: ["BoardCore"]),
        .testTarget(name: "BoardImportTests", dependencies: ["BoardImport"]),
        .testTarget(name: "BoardCommandsTests", dependencies: ["BoardCommands"]),
    ]
)
