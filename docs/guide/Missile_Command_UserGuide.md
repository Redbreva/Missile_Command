---
title: Missile Command
subtitle: macOS Native Edition, version 1.1
cover: ../11_micro.png
cover_alt: 8-Colour Micro mode
palette: 7A3300 D0601A FCE8DB
---
A native macOS recreation of Atari’s 1980 arcade classic Missile Command, built in Swift with AppKit, Metal, AVFoundation, GameController and CoreHaptics — zero external dependencies.

You defend six cities from waves of incoming missiles with three anti-missile batteries, aiming each shot so its blast catches the warheads before they land. Play in the chunky 8-Colour Micro mode, or switch at any time to Modern HD or an Arcade CRT.

# Gallery

| ![Title Screen](../00_title.png) | ![Wave 1 — Classic Atari](../02_wave1_classic.png) | ![Wave 3 — Emerald Command](../03_wave3_emerald.png) |
|---|---|---|
| ![Wave 6 — Crimson Horizon](../04_wave6_crimson.png) | ![Bonus Tally](../05_bonus_tally.png) | ![Arcade CRT Mode](../10_crt.png) |
| ![8-Colour Micro Mode](../11_micro.png) |  |  |

# Features
- **Authentic 1980 Arcade Gameplay (MissileCommandCore)**:
  - Three ABM batteries: **Alpha** (Left), **Delta** (Center — high-velocity fast interceptor), and **Omega** (Right), each with a 10-missile 1-2-3-4 pyramid reserve plus LOW and OUT indicators.
  - Six cities to defend, splitting MIRV ICBMs, Strategic Bombers & Killer Satellites (Wave 2+), and explosion-evading **Smart Bombs** (Wave 6+).
  - Authentic score multipliers (1× up to 6×), end-of-wave **Bonus Points** tally, **Bonus City** every 10,000 points (banked if all 6 cities survive and restored after the wave), fast-forward doom when all cities are lost, THE END climax, and persistent Top-8 3-initial High Scores (`~/Library/Application Support/MissileCommand/highscores.json`).
  - All 8 classic wave colour palettes cycling across waves.
- **2027-Grade Metal HDR Renderer & Illustrated Art**:
  - Procedural 4K mip-mapped texture atlas featuring multi-tower illuminated cities, armored bunker turrets, tactical interceptor missiles, swept-wing stealth bombers, solar-array satellites, star-finned smart bombs, and churned multi-lobe volumetric plasma explosions.
  - Linear-HDR (rgba16Float) offscreen lighting pass with sculpted valley horizon ridges, parallax mountain peaks, NORAD grid backdrop, city thermal hit flash, and up to 6 simultaneous dynamic point lights cast by fireballs, smart bombs, and ABMs.
  - 6-level bloom pyramid + ACES filmic tone mapping and particle effects (rising city-ruin smoke plumes, sparks, shockwaves, debris, and camera shake).
- **Three Display Modes** (G or **View** menu):
  - **Modern HD**: Sharp HDR optics, subtle chromatic aberration, bloom, and subtle film grain.
  - **Arcade CRT**: Curved CRT glass, scanlines, RGB shadow-mask phosphor grille, and rich halation.
  - **8-Colour Micro**: Retro 8-bit micro ordered Bayer dithering and crisp 3-bit hardware colours.
- **48 kHz Stereo Chip Synth + Reverb**:
  - Real-time polyBLEP square and 17-bit LFSR noise audio synthesis routed through a subtle hall reverb, with stereo-panned ABM launches, filtered fireball detonations, city collapses, bonus tally chimes, continuous flyer/smart-bomb warbles, and original title & game-over stingers.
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
./package_release.sh 1.1
```

## Regenerate Icon & Screenshots (Headless)
```
./bundle_app.sh
~/Developer/Builds/Missile_Command/.build/release/MissileCommandApp --icon assets/AppIcon.png
~/Developer/Builds/Missile_Command/.build/release/MissileCommandApp --snapshot ~/Developer/Builds/Missile_Command/snapshots
```
