---
title: Missile Command
subtitle: macOS Native Edition, version 1.2
cover: ../11_micro.png
cover_alt: BBC Micro mode
palette: 7A3300 D0601A FCE8DB
---
A native macOS recreation of Atari’s 1980 arcade classic Missile Command, built in Swift with AppKit, Metal, AVFoundation, GameController and CoreHaptics — zero external dependencies.

You defend six cities from waves of incoming missiles with three anti-missile batteries, aiming each shot so its blast catches the warheads before they land. Play in the crisp 8-bit BBC Micro mode, or switch at any time to an Arcade CRT or the realistic Modern HD edition.

# Gallery

| ![Title Screen](../00_title.png) | ![Wave 1 — Classic Atari](../02_wave1_classic.png) | ![Wave 3 — Emerald Command](../03_wave3_emerald.png) |
|---|---|---|
| ![Wave 6 — Crimson Horizon](../04_wave6_crimson.png) | ![Bonus Tally](../05_bonus_tally.png) | ![Arcade CRT Mode](../10_crt.png) |
| ![BBC Micro Mode](../11_micro.png) |  |  |

# Features
- **Authentic 1980 Arcade Gameplay (MissileCommandCore)**:
  - Three ABM batteries: **Alpha** (Left), **Delta** (Center — high-velocity fast interceptor), and **Omega** (Right), each with a 10-missile 1-2-3-4 pyramid reserve plus LOW and OUT indicators.
  - Six cities to defend, splitting MIRV ICBMs, Strategic Bombers & Killer Satellites (Wave 2+), and explosion-evading **Smart Bombs** (Wave 6+).
  - Authentic score multipliers (1× up to 6×), end-of-wave **Bonus Points** tally, **Bonus City** every 10,000 points (banked if all 6 cities survive and restored after the wave), fast-forward doom when all cities are lost, THE END climax, and persistent Top-8 3-initial High Scores (`~/Library/Application Support/MissileCommand/highscores.json`).
  - All 8 classic wave colour palettes cycling across waves.
- **Three Display Modes** (G or **View** menu):
  - **BBC Micro**: Authentic integer-grid 1980 8-bit pixel sprites, an 8×8 bitmap pixel font, nearest-neighbour sampling, a jet-black sky, stepped pixel ridge terrain and crisp colour-cycling blast spheres.
  - **Arcade CRT**: Built directly on the 8-bit BBC Micro version, seen through curved CRT glass with scanlines, an aperture-grille phosphor mask and gentle phosphor bloom.
  - **Modern HD**: Grounded, realistic military and aerospace art with no cartoon outlines: night-time city skylines with lit windows and aviation beacons, hardened concrete silos, Patriot-style interceptors, stealth flying-wing bombers, solar-array satellites, gunmetal manoeuvring warheads, billowing fireballs, and basalt terrain under a twilight sky, with HDR bloom and dynamic lighting.
- **Responsive Layout**: The playfield and side panels scale with the window, side-panel text shrinks to fit, and explosions are clipped to the arena, so the panels never overlap the game area when the window is resized.
- **Warmer Audio**: A 48 kHz multi-waveform synth (triangle, sine, warm saw, FM pad and filtered noise) through a hall reverb, with title and game-over music an octave lower and no square waves, and softer, lower sound effects.
- **New App Icon** in the realistic Modern HD style.
- **Full Multi-Device Controls**:
  - **Mouse / Trackpad**: Move cursor for 1:1 aiming; Left-click fires Nearest battery (or Left **Alpha** in 3-Button mode); Right-click fires fast **Delta** battery (or Right **Omega** in 3-Button mode); Middle-click fires **Delta**. Switch anytime in **Game → Toggle Mouse Fire Mode** or on the menu.
  - **Keyboard**: Arrow keys aim (Shift for fine aim), A/Z/1 Left (**Alpha**), S/X/2 Center Fast (**Delta**), D/C/3 Right (**Omega**), Space/Return Smart Nearest / Start, P/Esc Pause, G Cycle Display Mode, M Mute, F Toggle Fullscreen.
  - **PS5 DualSense / DualShock 4 & Xbox Wireless**:
    - **Left or Right Stick / D-Pad**: Smooth analog aiming or fine digital aim.
    - **L1 / L2 / Square (PS) / LB / LT / X (Xbox)**: Fire Left (**Alpha**).
    - **Triangle (PS) / Y (Xbox)**: Fire Center Fast (**Delta**).
    - **R1 / R2 / Circle (PS) / RB / RT / B (Xbox)**: Fire Right (**Omega**).
    - **Cross (PS) / A (Xbox)**: Smart Nearest / Confirm.
    - **Options (PS) / Menu (Xbox)**: Pause / Resume.
    - Includes CoreHaptics rumble and palette/damage-reactive DualSense light bar illumination.

# Building & Running

Everything builds outside iCloud Drive, in `~/Developer/Builds/Missile_Command` (`MISSILE_COMMAND_BUILD_DIR` to change it).

## Build the Standalone `.app` Bundle
```
./bundle_app.sh
open ~/Developer/Builds/Missile_Command/"Missile Command.app"
```

## Run Unit Tests
```
./run_tests.sh
```

Make release packages (DMG, zip, checksums in `~/Developer/Builds/Missile_Command/dist/`):

```
./package_release.sh 1.2
```

## Regenerate Icon & Screenshots (Headless)
```
./bundle_app.sh
~/Developer/Builds/Missile_Command/.build/release/MissileCommandApp --icon assets/AppIcon.png
~/Developer/Builds/Missile_Command/.build/release/MissileCommandApp --snapshot ~/Developer/Builds/Missile_Command/snapshots
```
