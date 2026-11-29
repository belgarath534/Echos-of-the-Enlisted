// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "EchoesOfTheEnlisted",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "EnlistedCore", targets: ["EnlistedCore"]),
        .executable(name: "sector9-sim", targets: ["Sector9Sim"]),
    ],
    targets: [
        // Pure-Swift game logic. No Apple-only frameworks, so it builds and
        // tests on Linux as well as macOS/iOS. Rendering (SpriteKit) and
        // spatial audio (PHASE) live in the app layer on top of this.
        .target(name: "EnlistedCore"),
        // Text-mode run of the Sector 9 slice, for testing logic without graphics.
        .executableTarget(name: "Sector9Sim", dependencies: ["EnlistedCore"]),
        .testTarget(name: "EnlistedCoreTests", dependencies: ["EnlistedCore"]),
    ]
)
