// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ScreenPilotCore",
    platforms: [.macOS(.v14), .iOS("27.0")],
    products: [.library(name: "ScreenPilotCore", targets: ["ScreenPilotCore"])],
    targets: [
        .target(name: "ScreenPilotCore"),
        .testTarget(name: "ScreenPilotCoreTests", dependencies: ["ScreenPilotCore"])
    ]
)
