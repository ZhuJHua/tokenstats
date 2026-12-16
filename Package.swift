// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TokenStats", defaultLocalization: "en", platforms: [.macOS(.v14)],
    products: [.library(name: "TokenStatsCore", targets: ["TokenStatsCore"]),
               .executable(name: "TokenStats", targets: ["TokenStats"])],
    targets: [.target(name: "TokenStatsCore", resources: [.process("Resources")]),
              .executableTarget(name: "TokenStats", dependencies: ["TokenStatsCore"]),
              .testTarget(name: "TokenStatsTests", dependencies: ["TokenStatsCore", "TokenStats"], resources: [.copy("Fixtures")])],
    swiftLanguageModes: [.v6]
)
