// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Storage",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "Storage", targets: ["Storage"]),
    ],
    targets: [
        .target(name: "Storage"),
        .testTarget(name: "StorageTests", dependencies: ["Storage"], path: "test"),
    ]
)
