# Starfighter Arcade

Native iPhone/iPad app (portrait and landscape) that plays Galaga-family arcade games through the
**mame2003-plus** libretro core, statically linked. Portrait: picture on top, controls below
(steering left, fire right). Landscape: picture in the centre, controls left/right. Private use
only; ROMs are never committed.

## STATUS & RESUME (read this first; keep it current)
**Resume protocol** – when the user says "weitermachen" (typically right after a `/clear`):
1. `git status` / `git log --oneline -15`; the tree should be clean. Read this section and the decision log.
2. `ls build/MameCore.xcframework` – if missing run `scripts/build_core.sh` (≈10 min, background it).
3. `xcodegen generate`, then build/test (commands below). Do the **next open milestone** below.
4. Work milestone by milestone: build + tests green, **zero warnings**, verify in the simulator
   (screenshots), update this STATUS section + decision log, commit, then tell the user
   "Meilenstein X fertig – bereit für /clear". Never start the next milestone in the same turn.

| Milestone | State |
|---|---|
| M1 scaffold, core build, ROM analysis | done (`2bd2369`) |
| M2 libretro bridge, renderer, game runs | done (`3c1dd7e`) |
| M3 audio, lifecycle | done (`30b95e7`) |
| M4 touch controls, controller, pause overlay | done, simulator-verified (`e3f2351`, `6e5a6db`) |
| M5 menu, hiscores, persistence, ROM error cards | done, simulator-verified (`3ed7030`, `6e5a6db`, `3a0a438`) |
| M5b Galaga '88 set 2 ("galaga88 v2.zip" = `galag88b`): content-based ROM install, set picker on the card | done, verified on iPhone SE sim: ZIP installed as `galag88b.zip`, picker shown, core log "Matched game driver: galag88b" |
| M5c other devices: SE and iPad Pro 13 game screens verified (portrait+landscape); Pro Max / iPad mini not run individually (same size-driven layout, between the verified extremes). Fix: steering pad shrinks on narrow zones (SE landscape touched the screen edge) | done |
| M6 polish | done: CRT, app icon, synthesised UI sounds (`UISounds`), launch screen colour, Reduce Motion in carousel/starfield. Card→game transition and VoiceOver/Dynamic Type audit moved to M7 |
| M8 new games: Arkanoid, Arkanoid 2, Marble Madness, OutRun | Arkanoid x2 and Marble verified in the simulator (finger-drag dial/trackball). OutRun runs with the three supplied sets (`outrun`, `outruna`, `outrunb`); steering, GAS/BRAKE/gears and tilt are wired, tilt unverified on a device |
| M7 hardening | done except hardware checks (see `docs/HANDOVER.md`): device build compiles (`-sdk iphoneos`, unsigned), XCUITest smoke tests (settings, start game + pause) green, README, repo pushed to GitHub `ios-starfighter-arcade`. Dynamic Type audit done (menu card, function bar, pause overlay), leak check done (RSS flat ~252 MB, only system `ListenerBinding` leaks). Settings and landscape checked at large text, accessibility-label XCUITest, handover report written. Open (need the user/hardware): real-device run, VoiceOver by ear |

**Open items (not yet done or not yet verified)**
- UI sounds (`UISounds`, square-wave blips on card change/play/settings) compile and the menu runs, but they were not heard (headless); volume 0.35.
- App icon is done (original, drawn by `scripts/make_icon.swift` into `App/Assets.xcassets`); launch screen is a plain dark colour (`LaunchBackground`, no image).
- Arcade font: spec asks for a free pixel font with licence in repo (e.g. Press Start 2P, SIL OFL). Not bundled; UI uses system monospaced. **Downloading a font needs the user's OK** (state file, source, size first).
- Matched-geometry transition card → game: namespace/emblem exist in `GameCard`, not yet used by `GameScreen`.
- Device build compiles unsigned; `Config/Signing.xcconfig` has an empty `DEVELOPMENT_TEAM`. No real-device fps measurement yet (simulator ≈ 60 fps).
- Real game controller untested (simulator only has a virtual pad). Galaga '88 buttons B/C: unknown which ones the game reads (default shows one fire button).
- VoiceOver by ear (labels audited by `testAccessibilityLabels` only). Dynamic Type verified at AX5 on menu, game bar and pause (portrait, iPhone 17 Pro); settings also checked; SE/iPad and landscape menu/pause not.
- Pro Max and iPad mini game screens not checked individually.
- Core log shows harmless notes only: "audio sample(s) not found" (optional samples) – no ROM errors for either Galaga '88 set. Ask the user for the exact standalone-MAME message about set 1 if it matters.

**Environment pitfalls (learned the hard way)**
- Logic tests without a simulator: `swift test --package-path Packages/LogicTests` (macOS; separate package that symlinks `Sources/Games`; the main package has iOS-only modules). Do not use an env var in `Packages/Package.swift` – SwiftPM's manifest cache ignores it and Xcode then sees the wrong manifest.
- Booting the **iPhone SE (3rd gen) simulator wedged CoreSimulator again** (install hung, `simctl list` hung). Use the SA iPhone 17 Pro for everything first; try SE / iPad only one at a time, and expect to need the service restart.
- Boot **one** simulator at a time. Booting three in parallel wedged CoreSimulator (every `simctl`/`xcodebuild test` then hangs). Recovery: user runs `killall -9 com.apple.CoreSimulator.CoreSimulatorService` and restarts the Claude app; the agent sandbox cannot kill it.
- Simulator screenshots lag 1–3 s behind (they often show the previous screen or a rotation animation): take a second screenshot.
- No `timeout`/long `sleep` in the Bash tool: wait with `S=$(date +%s); until [ $(( $(date +%s) - S )) -ge N ]; do sleep 2; done`.
- Game boot has a ~25 s power-on self test; coin/start only work after it (`-autocoin 24`).
- Always pass the simulator by UDID (`xcrun simctl list devices` → "SA …" devices) for `xcodebuild -destination "platform=iOS Simulator,id=…"`.
- After adding/removing files or editing `project.yml`: `xcodegen generate`.

## Games (verified by CRC against `vendor/mame2003-plus/metadata/mame2003-plus.xml`)
| ZIP | Shortname | Driver | Notes |
|---|---|---|---|
| galaga.zip | `galaga` | galaga.c | Namco rev. B. New-style filenames; core loads by CRC |
| galaga3a.zip | `galaga3a` | gaplus.c | "Galaga 3 (set 2)", Gaplus hardware, self-contained ZIP |
| galaga88.zip | `galaga88` | namcos1.c | Set 1 |
| arkanoidu.zip | `arknoidu` | arkanoid.c | Arkanoid (US), self-contained ZIP; installed as `arknoidu.zip` |
| arknoid2.zip | `arknoid2` | tnzs.c | Arkanoid - Revenge of DOH (World) |
| marble.zip | `marble` | atarisy1.c | Marble Madness (set 1), trackball |
| outrun.zip, outruna.zip, outrunb.zip | `outrun` / `outruna` / `outrunb` | outrun.c | Sets 1, 2, 3 (picker on the card). A newer-MAME dump with other sprite-ROM CRCs is rejected by the core ("Required files are missing"); the supplied sets match. OutRun 2 (`outr2*`, Chihiro) is unsupported |
Galaga '84 is dropped (not in mame2003-plus, and a required ROM is missing from the ZIP).

## Architecture
- `App/` – SwiftUI app entry and lifecycle, `project.yml` (XcodeGen) generates the Xcode project.
- `Packages/` – local SPM modules:
  - `Emulator` – `CLibretroBridge` (C: libretro callbacks → Swift context) + `EmulatorCore` (Swift).
  - `Rendering` – Metal (`CAMetalLayer`), rotation, integer/sharp-bilinear scaling, optional CRT shader.
  - `Audio` – `AVAudioEngine` source node fed from a lock-free SPSC ring buffer.
  - `Input` – input state bitset, virtual joystick, GameController.
  - `Games` – catalog, ROM installer and validation, hiscore reader.
  - `UI` – menu, game screen, controls, pause overlay, settings.
- `vendor/mame2003-plus` – git submodule, pinned commit `90149e76`.
- `build/MameCore.xcframework` – generated by `scripts/build_core.sh`, gitignored.

## Commands
```bash
scripts/build_core.sh            # core → build/MameCore.xcframework (device + simulator), ~10 min
xcodegen generate                # project.yml → StarfighterArcade.xcodeproj
xcodebuild -project StarfighterArcade.xcodeproj -scheme StarfighterArcade \
  -destination 'platform=iOS Simulator,name=SA iPhone 17 Pro' build test
```
Simulators used: `SA iPhone 17 Pro`, `SA iPhone 17 Pro Max`, `SA iPhone SE (3rd generation)`, `SA iPad Pro 13`, `SA iPad mini` (iOS 27.2).

**M8 open**: OutRun tilt on a real device (no motion in the simulator), hiscores for the four new games (no verified `.hi` layout, so none shown), Arkanoid 2P/cocktail dial not wired, controller support for dial/trackball (touch surface stays visible).

## Conventions
- Swift 6 strict concurrency, `@Observable` for state, no warnings (treat warnings as errors in app target).
- Emulation runs on its own thread; nothing on that thread touches UIKit/SwiftUI.
- C bridge stays thin: no logic beyond forwarding callbacks.
- All visual assets are original (SwiftUI/Metal/SF Symbols). No Namco artwork, logos, sprites or screenshots.
- Strings via `Localizable.xcstrings` (de, en).
- One git commit per milestone, each verified by build + test/screenshot.
- Screenshots that show game graphics stay in `build/screenshots/` (gitignored); only UI-only screenshots go to `docs/screenshots/`.
- Debug launch arguments for headless screenshots: `-autostart <gameID>`, `-autocoin <seconds>`, `-forceTouchControls YES`, `-breakRom <gameID> -breakKind missing|invalid|mismatch` (DEBUG builds only; the simulator always exposes a virtual "Gamepad", which hides the touch controls), e.g. `xcrun simctl launch <dev> com.example.StarfighterArcade -autostart galaga -autocoin 12`.

## Decision log
- 2026-10-31: Large windows (width >= 600 pt, i.e. iPad) keep the touch zone compact (190 pt, OutRun 240) so the picture gets the height; in landscape a picture wider than 60 % of the window (4:3 games) may use the width minus 2 x 210 pt for the side panels (never less than before, phones unchanged). Optional **overlay mode** (`SettingsStore.overlayControls`, default off): the picture is as large as its aspect allows on the whole screen (tablets: safe area ignored), function bar and controls float over it at 75 % opacity; on a phone in portrait they use the free area below the picture; trackball games need no pad.
- 2026-10-31 (M8): Controls are chosen per game by `GameDescriptor.controls` (`stickAndFire`, `paddle`, `trackball`, `driving`) and the picture aspect by `displayAspect` (portrait 3:4, OutRun/Marble 4:3). The core reads dial and trackball as **relative RETRO_DEVICE_MOUSE** (`mame2003-plus_xy_device=mouse`), analog axes as RETRO_DEVICE_ANALOG; `InputState` carries `addPointerDelta` and `setAnalog`, `LibretroCore.inputState` answers both. Finger drags go through `PointerPadView`.
- 2026-10-31 (M8): Paddle gain: `paddleSweepUnits` = core units for a full sweep across the paddle zone, calibrated in the simulator (Arkanoid 1700, Arkanoid 2 500: the dial moves the paddle ≈0.1 / 0.25 px per unit). Marble Madness: the driver turns the trackball 45° (`trakball_r`), so `isometricPointer` mixes finger x/y into the two axes; `pointerUnitsPerPixel` 18 (≈0.85 finger-to-ball on first measurement). Marble's finger surface is the picture itself (transparent overlay) plus a pad below.
- 2026-10-31 (M8): OutRun: mame2003-plus builds it with `HANGON_DIGITAL_CONTROLS` (outrun.c line 36): **Button 1 (RetroPad B) = accelerate, Button 2 (A) = brake, Button 3 (Y) = low gear, Button 4 (X) = high gear**; only steering is analog (left stick X, -X = left; d-pad left/right also works). Verified headless on the music-select screen and by driving (B moves the car, analog Y only flips the gear). Touch UI: GAS/BRAKE/HI/LO buttons plus steering pad; tilt: wheel angle -> analog X, pitch -> B/A with hysteresis (`TiltController.schmitt`); gamepad: stick X, triggers, Y. Tilt itself is unverified on a device (no motion in the simulator); `-fakeAnalog s,g,b` injects the same signals.
- 2026-10-31 (M8): ROM ZIPs are bundled as individual resources (`roms/` with `excludes: outr2*`), not as a folder reference: a post-build script that deletes files breaks the code signature, and `EXCLUDED_SOURCE_FILE_NAMES` does not apply to folder references. AppModel installs every ZIP from `Bundle.main.resourceURL` by content; `RomLibrary.diagnose` reports a rejected ZIP with a matching name ("N files missing or different") instead of "file missing".
- 2026-10-31: Function bar capped at xxxLarge (game controls must fit beside the picture); pause overlay panel in a centred ScrollView. Leak check: `leaks` on the simulator process after 1 min of Galaga: 153 leaks / 9.6 KB, all system `ListenerBinding`; RSS constant.
- 2026-10-31: Dynamic Type: the game card is a vertical ScrollView (min height = card) so PLAY stays reachable at accessibility sizes; header capped at accessibility1; hi-score row stacks vertically at accessibility sizes.
- 2026-10-31: UI sounds are synthesised at start-up (no audio assets), `.ambient` category like the game; launch screen = background colour only via `INFOPLIST_KEY_UILaunchScreen_BackgroundColor`.
- 2026-10-31: App icon is generated by `scripts/make_icon.swift` (CoreGraphics, original neon fighter), single 1024 px asset in `App/Assets.xcassets`.
- 2026-10-31: Core = mame2003-plus (no JIT, static). Pinned at `90149e76`.
- 2026-10-31: Galaga '84 dropped by user (hack absent from core; `gg1-7` CRC 8995088d missing).
- 2026-10-31: Core built via its own Makefile (`platform=ios-arm64`, CC/target overridden per slice, `MINVERSION=` cleared) plus `scripts/core_static.mk`: the core's own `STATIC_LINKING=1` mode omits libretro-common (undefined symbols at link), so we archive all objects ourselves.
- 2026-10-31: Xcode project generated with XcodeGen (`project.yml` is the source of truth).
- 2026-10-31: User request: iPhone **and iPad** (originally portrait only; landscape added below). `TARGETED_DEVICE_FAMILY=1,2`, `UIRequiresFullScreen=YES`; layout is driven by the window size (not device idiom) because newer iPadOS may ignore the full-screen key and hand us any window shape.
- 2026-10-31: User request: additional **landscape mode** on all devices. Portrait: picture top, controls bottom. Landscape: picture full height in the centre, joystick left, fire right, function buttons beside the picture. Switches automatically with device orientation; pinning only via the iOS rotation lock (no in-app lock). Supersedes "portrait only".
- 2026-10-31: User request: controls = left/right steering on the left, fire on the right; a "left-handed" setting mirrors the sides in portrait and landscape. Games whose driver also reads up/down get an 8-way stick instead (checked per driver in M4).
- 2026-10-31: User request: optional CRT simulation (scanlines, shadow mask, slight curvature, vignette) as a Metal pass behind a settings toggle (M6).
- 2026-10-31: ROM folder is bundled as a folder reference as specified; `galaga84.zip` therefore ships too but is ignored by the catalog.
- 2026-10-31: Rotation: `mame2003-plus_tate_mode=disabled`. The core then probes SET_ROTATION, undoes MAME's own rotation and reports 3 (90° cw) for the ROT90 games; the Metal shader rotates. (TATE on reports 0, meant for physically rotated monitors — the plan's assumption was wrong, verified in `src/mame2003/video.c` and by test.)
- 2026-10-31: Metal shaders are compiled at runtime from the bundled `.metal` source: Xcode 27 ships without the offline Metal toolchain (`xcodebuild -downloadComponent MetalToolchain` would be needed).
- 2026-10-31: Core built with `-fno-common` (large tentative definitions caused an ld alignment warning) and `GIT_VERSION` from the submodule.
- 2026-10-31: All 16-bit frames are converted to BGRA8 on the CPU (64k LUT): `b5g6r5Unorm` is not supported on the simulator's GPU (crashed in MTLTextureDescriptor), 0RGB1555 has no Metal format.
- 2026-10-31: Aspect: mame2003-plus reports geometry already rotated (224x288, 0.75) while frames are 288x224 + rotation 3; `Geometry.displayAspectRatio` detects which convention a core uses.
- 2026-10-31: arm64 only: the core has no x86_64 slice, so the simulator build excludes x86_64 (Intel Macs unsupported).
- 2026-10-31: Menu card info texts are original wording (String Catalog keys `INFO_*`); `HomeView` parallax uses iOS 18's `onScrollGeometryChange` and degrades to a still sky on iOS 17.
- 2026-10-31: Hiscores: read from the core's own `.hi` files (`save/mame2003-plus/hi/<name>.hi`). Digit layouts per game are in `HiscoreDecoder` and were verified by writing 31200 into a file and reading it back from the core's rendered screen (galaga88 stores digits most-significant-first, /10; the other two least-significant-first). The card shows a score only if it beats the factory default (the core writes the file on every exit).
- 2026-10-31: ROM variants: a game can have several ROM sets (`GameVariant`; Galaga '88: set 1 `galaga88`, set 2 `galag88b`, differing only in `g8x_p6`). ZIPs are recognised by CRC+size, not file name, and installed as `<shortname>.zip` (the core derives the game from the file name); the card shows a picker when more than one set is installed, the choice persists, hiscores are the best over all sets. User-supplied `galaga88 v2.zip` (2026-10-31) is set 2 (25/25 CRCs vs the core DAT). Why standalone MAME complained about the first set is unknown (message not provided); our core loads both sets without problems.
- 2026-10-31: Linker needs no extra system libs: the core builds its own zlib (`lib/zlib`) and has no C++.
