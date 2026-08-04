// swift-tools-version: 6.0
import PackageDescription

let package = Package(
  name: "BZFlagSwift",
  platforms: [.macOS(.v14)],
  products: [
    .executable(name: "BZFlagSwift", targets: ["BZFlagSwiftApp"]),
    .executable(name: "BZFlagProtocolProbe", targets: ["BZFlagProtocolProbe"])
  ],
  dependencies: [
    .package(url: "https://github.com/swiftlang/swift-docc-plugin.git", from: "1.5.0")
  ],
  targets: [
    .target(name: "BZFlagCore"),
    .target(
      name: "BZFlagNetwork",
      dependencies: ["BZFlagCore"],
      linkerSettings: [.linkedFramework("Network")]
    ),
    .executableTarget(
      name: "BZFlagSwiftApp",
      dependencies: ["BZFlagCore", "BZFlagNetwork"],
      linkerSettings: [
        .linkedFramework("AppKit"),
        .linkedFramework("SceneKit")
      ]
    ),
    .executableTarget(
      name: "BZFlagProtocolProbe",
      dependencies: ["BZFlagNetwork"],
      linkerSettings: [.linkedFramework("Network")]
    ),
    .testTarget(name: "BZFlagCoreTests", dependencies: ["BZFlagCore"]),
    .testTarget(name: "BZFlagNetworkTests", dependencies: ["BZFlagNetwork"])
  ]
)
