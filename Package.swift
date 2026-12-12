// swift-tools-version: 5.9
import PackageDescription

let package = Package(
  name: "AirPodsPause",
  platforms: [.macOS(.v14)],
  targets: [
    .target(name: "PauseCore"),
    .executableTarget(name: "AirPodsPause", dependencies: ["PauseCore"]),
    .testTarget(name: "PauseCoreTests", dependencies: ["PauseCore"]),
  ]
)
