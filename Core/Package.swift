// swift-tools-version:5.7
// Only used to run the game-rule tests (`swift test`). The Xcode project compiles these sources directly.
import PackageDescription

let package = Package(
    name: "GeoCore",
    products: [.library(name: "GeoCore", targets: ["GeoCore"])],
    targets: [
        .target(name: "GeoCore"),
        .testTarget(name: "GeoCoreTests", dependencies: ["GeoCore"]),
    ]
)
