// swift-tools-version: 6.0
import PackageDescription

// Pure-Swift logic tests that run on the Mac without a simulator:
//   swift test --package-path Packages/LogicTests
// `Sources/Games` is a symlink to the real module, so these tests exercise the shipping code.
// (A separate package, because the main package contains iOS-only modules that do not build for macOS.)
let package = Package(
    name: "GamesLogic",
    platforms: [.macOS(.v14)],
    products: [.library(name: "Games", targets: ["Games"])],
    targets: [
        .target(name: "Games", path: "Sources/Games"),
        .testTarget(name: "GamesTests", dependencies: ["Games"], path: "Tests/GamesTests"),
    ],
    swiftLanguageModes: [.v6]
)
