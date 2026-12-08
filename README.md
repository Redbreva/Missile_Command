# Missile Command (macOS Native Edition) — v1.2

A standalone, native macOS recreation of the 1980 Atari arcade classic **Missile Command**, built in Swift with **AppKit**, **Metal**, **AVAudioEngine**, **GameController**, and **CoreHaptics** — with zero external dependencies.

Version **1.2** adds an authentic 8-bit **BBC Micro** mode with an **Arcade CRT** mode built on it, redraws **Modern HD** in a realistic military/aerospace style, fixes the side panels overlapping the game area on window resize, and replaces the square-wave music with warmer, octave-lower synth voices, while preserving the exact `MissileCommandCore` simulation.

## Gallery

| Title Screen | Wave 1 — Classic Atari |
|---|---|
| ![Title Screen](docs/00_title.png) | ![Wave 1](docs/02_wave1_classic.png) |

| Wave 3 — Emerald Command | Wave 6 — Crimson Horizon |
|---|---|
| ![Wave 3](docs/03_wave3_emerald.png) | ![Wave 6](docs/04_wave6_crimson.png) |

| Bonus Tally | Arcade CRT Mode | BBC Micro Mode |
|---|---|---|
| ![Bonus Tally](docs/05_bonus_tally.png) | ![Arcade CRT](docs/10_crt.png) | ![BBC Micro](docs/11_micro.png) |

## Downloads

| Release | What | Files |
|---|---|---|
| **v1.2** | Current version (this code) | `Missile-Command-v1.2-macOS-arm64.dmg`, `Missile-Command-v1.2-macOS-arm64.zip` |
| **v1.1** | HDR renderer release | `Missile-Command-v1.1-macOS.zip` |
| **v1.0** | First release | `Missile-Command-v1.0-macOS-arm64.dmg`, `Missile-Command-v1.0-macOS-arm64.zip` |

Both are on the [Releases](../../releases) page. The app is ad hoc signed, not notarised: the first time, right-click **Missile Command.app** and choose **Open** (or allow it in **System Settings › Privacy & Security**).

## Key Features

- **Authentic 1980 Arcade Gameplay (`MissileCommandCore`)**:
  - Three ABM batteries: **Alpha** (Left), **Delta** (Center — high-velocity fast interceptor), and **Omega** (Right), each with a 10-missile `1-2-3-4` pyramid reserve plus `LOW` and `OUT` indicators.
  - Six cities to defend, splitting MIRV ICBMs, Strategic Bombers & Killer Satellites (Wave 2+), and explosion-evading **Smart Bombs** (Wave 6+).
  - Authentic score multipliers (`1×` up to `6×`), end-of-wave **Bonus Points** tally, **Bonus City** every 10,000 points (banked if all 6 cities survive and restored after the wave), fast-forward doom when all cities are lost, `THE END` climax, and persistent Top-8 3-initial High Scores (`~/Library/Application Support/MissileCommand/highscores.json`).
  - All 8 classic wave colour palettes cycling across waves.
- **Three Display Modes** (`G` or **View** menu):
  - **BBC Micro**: Authentic integer-grid 1980 8-bit pixel sprites (`RetroArt.swift`), an `8×8` bitmap pixel font, nearest-neighbour sampling, a jet-black sky, stepped pixel ridge terrain and crisp colour-cycling blast spheres (no dithering).
  - **Arcade CRT**: Built directly on the 8-bit BBC Micro version, with CRT barrel curvature, scanlines, an aperture-grille phosphor mask and gentle phosphor bloom.
  - **Modern HD**: Grounded, realistic military/aerospace art with no cartoon outlines — night-time skylines with lit windows and aviation beacons, hardened concrete NORAD silos, Sprint/Patriot-style interceptors, stealth flying-wing bombers, solar-array satellites, gunmetal MaRV warheads, billowing thermobaric fireballs, and basalt/shale terrain under a twilight sky, with a linear-HDR Metal pipeline, bloom, ACES tone mapping and up to 6 dynamic point lights.
- **Responsive Layout**: Adaptive playfield and side-panel scaling, width-clamped panel text and arena scissor clipping, so the side panels never overlap the game area on window resize.
- **Warmer Audio**: 48 kHz multi-waveform synth (`triangle`, `sine`, `warmSaw`, `fmPad`, filtered `noise`) + hall reverb, with octave-lower, non-square title and game-over music and softer SFX.
- **New App Icon** in the realistic Modern HD style.

## Controls

- **Mouse / Trackpad**: Move cursor for 1:1 aiming; Left-click fires Nearest battery (or Left **Alpha** in 3-Button mode); Right-click fires fast **Delta** battery (or Right **Omega** in 3-Button mode); Middle-click fires **Delta**. Switch anytime in **Game → Toggle Mouse Fire Mode** or on the menu.
- **Keyboard**: Arrow keys aim (`Shift` for fine aim), `A`/`Z`/`1` Left (**Alpha**), `S`/`X`/`2` Center Fast (**Delta**), `D`/`C`/`3` Right (**Omega**), `Space`/`Return` Smart Nearest / Start, `P`/`Esc` Pause, `G` Cycle Display Mode, `M` Mute, `F` Toggle Fullscreen.
- **PS5 DualSense / DualShock 4 & Xbox Wireless**:
  - **Left or Right Stick / D-Pad**: Smooth analog aiming or fine digital aim.
  - **L1 / L2 / Square (PS) / LB / LT / X (Xbox)**: Fire Left (**Alpha**).
  - **Triangle (PS) / Y (Xbox)**: Fire Center Fast (**Delta**).
  - **R1 / R2 / Circle (PS) / RB / RT / B (Xbox)**: Fire Right (**Omega**).
  - **Cross (PS) / A (Xbox)**: Smart Nearest / Confirm.
  - **Options (PS) / Menu (Xbox)**: Pause / Resume.
  - Includes CoreHaptics rumble and palette/damage-reactive DualSense light bar illumination.

## User Guide

The illustrated user guide, `Missile_Command_UserGuide.pdf`, is packed beside the app in the release downloads.

It is built from `docs/guide/Missile_Command_UserGuide.md` by `python3 docs/guide/build_guide.py` (it needs `wordcraft-cli`, and Swift to check the page layout). Edit the Markdown, not the PDF: the PDF is not kept in the repository, and `./package_release.sh` rebuilds it.

## Building & Testing

Everything builds outside iCloud Drive, in `~/Developer/Builds/Missile_Command` (`MISSILE_COMMAND_BUILD_DIR` to change it).

### Build the Standalone `.app` Bundle
```zsh
./bundle_app.sh
open ~/Developer/Builds/Missile_Command/"Missile Command.app"
```

### Run Unit Tests
```zsh
./run_tests.sh
```

Make release packages (DMG, zip, checksums in `~/Developer/Builds/Missile_Command/dist/`):

```zsh
./package_release.sh 1.2
```

### Regenerate Icon & Screenshots (Headless)
```zsh
./bundle_app.sh
~/Developer/Builds/Missile_Command/.build/release/MissileCommandApp --icon assets/AppIcon.png
~/Developer/Builds/Missile_Command/.build/release/MissileCommandApp --snapshot ~/Developer/Builds/Missile_Command/snapshots
```

## Project Structure

| Path | What |
|---|---|
| `Sources/MissileCommandCore/` | The game: engine (`GameEngine.swift`), entities, waves (`WaveConfig.swift`), the wave colours (`ArcadePalettes.swift`), high scores |
| `Sources/MissileCommandApp/` | The Mac app: Metal renderer and shaders (`Renderer.swift`, `Shaders.swift`), HD art (`Art.swift`), 8-bit art and pixel font (`RetroArt.swift`), sprite atlas (`Atlas.swift`), screens and effects, audio, input, app icon and `--snapshot` |
| `Tests/MissileCommandCoreTests/` | The tests |
| `assets/` | The app icon |
| `docs/` | The gallery pictures, and `guide/` (the user guide's source) |
| `bundle_app.sh`, `run_tests.sh`, `package_release.sh` | Build the app, run the tests, make the release downloads |
