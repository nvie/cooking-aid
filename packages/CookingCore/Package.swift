// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "CookingCore",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "CookingCore", targets: ["CookingCore"]),
    ],
    targets: [
        .target(name: "CookingCore"),
        .testTarget(name: "CookingCoreTests", dependencies: ["CookingCore"], path: "test"),
    ]
)
