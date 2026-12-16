// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TokenDeck", defaultLocalization: "en", platforms: [.macOS(.v14)],
    products: [.library(name: "TokenDeckCore", targets: ["TokenDeckCore"]),
               .executable(name: "TokenDeck", targets: ["TokenDeck"])],
    targets: [.target(name: "TokenDeckCore", resources: [.process("Resources")]),
              .executableTarget(name: "TokenDeck", dependencies: ["TokenDeckCore"]),
              .testTarget(name: "TokenDeckTests", dependencies: ["TokenDeckCore", "TokenDeck"], resources: [.copy("Fixtures")])],
    swiftLanguageModes: [.v6]
)
