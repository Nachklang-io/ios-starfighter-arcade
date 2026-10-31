# Handover – Starfighter Arcade

State: 2026-10-31. Private-use iPhone/iPad app that runs Galaga, Galaga 3 (set 2) and Galaga '88
(two ROM sets) through a statically linked mame2003-plus libretro core. ROMs are never committed.

## What works (verified in the simulator)
- Core builds for device and simulator (`scripts/build_core.sh`); games boot, render (Metal, rotation,
  scaling, optional CRT), play audio, pause/resume on interruptions and backgrounding.
- Touch controls (portrait and landscape, left-handed mirror, autofire, haptics), game controllers
  (virtual pad only), pause overlay, settings, hiscores, ROM install/validation with error cards.
- Menu carousel with synthesised UI sounds, Reduce Motion support, de/en strings.
- Tests: logic tests (`swift test --package-path Packages/LogicTests`), XCUITests (settings, start + pause,
  accessibility labels on menu/game/pause), all green; zero build warnings in the app target.
- Dynamic Type: checked at the largest accessibility size on menu, settings, game bar, pause overlay
  (iPhone 17 Pro portrait; game bar also landscape). Memory flat (~252 MB) over a minute of play;
  `leaks` shows only system `ListenerBinding` objects.

## Not done / not verified
- **Real device**: only a compile-only unsigned device build exists. Set `DEVELOPMENT_TEAM` and a unique
  bundle id in `Config/Signing.xcconfig`, then run. No real-device fps, audio latency or thermal data.
- **VoiceOver** was never run by ear; only the labels are audited by an automated test.
- **Real game controller** untested. Galaga '88 buttons B/C: unknown which ones the game reads.
- UI sounds compile and run but were not heard (headless).
- Large-text checks skipped: iPhone SE, iPad, landscape for menu/settings/pause.
- Arcade pixel font not bundled (needs your OK to download, e.g. Press Start 2P, SIL OFL).
- Matched-geometry transition card → game not wired up.
- Intel Macs unsupported (core is arm64 only).

## Pitfalls
See "Environment pitfalls" in `CLAUDE.md` (CoreSimulator wedging, one simulator at a time, screenshot lag,
POST delay before coin/start works).
