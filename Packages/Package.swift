// swift-tools-version: 6.0
import PackageDescription

// The libretro core itself (build/MameCore.xcframework) is linked by the app
// target in project.yml. CLibretroBridge only declares the retro_* symbols via
// libretro.h, so these modules link once they end up inside the app.
let package = Package(
    name: "StarfighterKit",
    defaultLocalization: "en",
    platforms: [.iOS(.v17)],
    products: [
        .library(name: "Games", targets: ["Games"]),
        .library(name: "Emulator", targets: ["Emulator"]),
        .library(name: "Audio", targets: ["Audio"]),
        .library(name: "Rendering", targets: ["Rendering"]),
        .library(name: "Input", targets: ["Input"]),
        .library(name: "UI", targets: ["UI"]),
    ],
    targets: [
        .target(name: "CLibretroBridge"),
        .target(name: "CAudioRing"),
        .target(name: "Emulator", dependencies: ["CLibretroBridge"]),
        .target(name: "Audio", dependencies: ["CAudioRing"]),
        .target(
            name: "Rendering",
            dependencies: ["Emulator"],
            resources: [.copy("Shaders.metal")]
        ),
        .target(name: "Games"),
        .target(name: "Input", dependencies: ["Emulator"]),
        .target(
            name: "UI",
            dependencies: ["Emulator", "Rendering", "Audio", "Input", "Games"],
            resources: [.process("Resources")]
        ),
    ],
    swiftLanguageModes: [.v6]
)
