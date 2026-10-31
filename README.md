# Starfighter Arcade

A native iPhone and iPad app that plays the Galaga family of arcade games through the
[mame2003-plus](https://github.com/libretro/mame2003-plus-libretro) libretro core, statically linked.
Portrait and landscape, touch controls built for thumbs, optional CRT look. SwiftUI + Metal, Swift 6.

<p align="center"><img src="docs/screenshots/menu.png" width="320" alt="Main menu"></p>

> **Private use only.** The repository contains no ROMs, no Namco artwork, logos or sprites.
> You supply your own legally obtained ROM ZIPs. All visuals and sounds of the app are original.

## Features

- **Games:** Galaga, Galaga 3 (set 2, Gaplus hardware), Galaga '88 (both ROM sets selectable per card).
- **Layouts:** portrait (picture on top, controls below) and landscape (picture centred, controls left/right),
  following the device orientation; iPhone and iPad.
- **Controls:** steering pad and fire button, left-handed mirroring, dynamic or fixed stick, autofire,
  adjustable size, haptics; MFi/Xbox/PlayStation controllers via GameController.
- **Picture:** Metal renderer with sharp or integer scaling and an optional CRT pass
  (scanlines, shadow mask, curvature, vignette).
- **Sound:** low-latency `AVAudioEngine` output; the silent switch mutes the game; pauses on calls
  and when headphones are unplugged.
- **Menu:** card carousel with parallax starfield, hi-scores read from the core's own save files,
  clear ROM error cards (missing / invalid / mismatching files), German and English.
- **Accessibility:** labelled controls, Reduce Motion respected.

## Requirements

- Xcode 27, iOS 17+ deployment target, Apple silicon Mac (the core has no x86_64 slice).
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).
- Your own ROM ZIPs: `galaga.zip`, `galaga3a.zip`, `galaga88.zip` (and optionally the second Galaga '88 set).
  ZIPs are recognised by CRC and size, not by file name.

## Build

```bash
git clone --recurse-submodules https://github.com/ringind/ios-starfighter-arcade.git
cd ios-starfighter-arcade
scripts/build_core.sh      # builds build/MameCore.xcframework (device + simulator), ~10 min
cp /path/to/your/roms/*.zip roms/
xcodegen generate
xcodebuild -project StarfighterArcade.xcodeproj -scheme StarfighterArcade \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' build test
```

Logic tests that need no simulator: `swift test --package-path Packages/LogicTests`.

### Running on a device

Edit `Config/Signing.xcconfig`: set `DEVELOPMENT_TEAM` to your Team ID (a free personal team works) and
change `PRODUCT_BUNDLE_IDENTIFIER` to something unique to you. Then run the scheme on your device.

## Architecture

| Module | Role |
|---|---|
| `Emulator` | C bridge to libretro callbacks and the Swift emulation session (own thread) |
| `Rendering` | Metal layer, rotation, scaling, CRT shader |
| `Audio` | `AVAudioEngine` source node fed from a lock-free ring buffer, session policy |
| `Input` | input bitset, joystick digitiser, GameController |
| `Games` | catalog, ROM validation and installer, hi-score reader |
| `UI` | menu, game screen, controls, pause overlay, settings |

`project.yml` is the source of truth for the Xcode project. `CLAUDE.md` holds the decision log and project status.

## Debug launch arguments (DEBUG builds)

`-autostart <gameID>`, `-autocoin <seconds>`, `-forceTouchControls YES`,
`-breakRom <gameID> -breakKind missing|invalid|mismatch`.

## Licence

The app code is for private use. The mame2003-plus core (`vendor/`) is under its own non-commercial
licence; ROMs belong to their respective rights holders.
