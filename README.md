# Missile Command (macOS Native Edition)

A standalone, native macOS recreation of the 1980 Atari arcade classic **Missile Command**, built in Swift with **AppKit**, **Metal**, **AVAudioEngine**, **GameController**, and **CoreHaptics** — with zero external dependencies.

## Features

- **Authentic 1980 Arcade Gameplay**:
  - 3 Anti-Ballistic Missile batteries: **Alpha** (Left), **Delta** (Center — high-velocity fast interceptor), and **Omega** (Right), each with a 10-missile `1-2-3-4` pyramid, `LOW` (<=3) and `OUT` indicators.
  - 6 cities to defend, MIRV splitting ICBMs, Bombers & Killer Satellites (Wave 2+), and explosion-evading **Smart Bombs** (Wave 6+).
  - Authentic score multipliers (`1×` up to `6×`), animated end-of-wave **Bonus Points** tally, **Bonus City** every 10,000 points (banked if all 6 cities survive and restored after the wave), fast-forward doom when all cities are lost, `THE END` climax, and persistent Top-8 **3-initial High Score Table** (`~/Library/Application Support/MissileCommand/highscores.json`).
  - 8 authentic Atari color palettes cycling every 2 waves.
- **High-Resolution Retina Metal Renderer**:
  - Two-pass `1600×1200` `rgba16Float` HDR pipeline with multi-ring phosphor bloom and procedural color-cycling plasma fireballs at up to 120 FPS.
  - Three selectable display modes (`G` or **View** menu): **Phosphor HD** (default), **Arcade CRT** (barrel curvature, scanlines, aperture grille), and **Pure Crisp**.
- **Native 48 kHz Stereo POKEY-Inspired Audio**:
  - Real-time procedural synthesis using 17-bit LFSR noise, resonant launch filters, sub-bass explosion drops, siren alerts, bomber/satellite warbles, and stereo panning across the playfield.
- **Full Multi-Device Controls**:
  - **Mouse / Trackpad**: Move cursor to aim; Left-click fires nearest battery (or Left battery in 3-Button mode), Right-click fires fast Center battery (Delta) (or Right battery in 3-Button mode). Switch modes in **Game → Mouse Fire Mode**.
  - **Keyboard**: Arrow keys aim (`Shift` for precision slow aim), `A`/`Z`/`1` Left (`Alpha`), `S`/`X`/`2` Center (`Delta`), `D`/`C`/`3` Right (`Omega`), `Space`/`Return` Smart Nearest / Start, `P`/`Esc` Pause, `G` Cycle Display Mode, `M` Mute, `F` Toggle Fullscreen.
  - **PS5 DualSense / DualShock 4 & Xbox Wireless (Bluetooth)**:
    - **Left or Right Stick**: Smooth analog aiming with radial deadzone and acceleration curve (`D-Pad` for fine aim / high-score entry).
    - **L1 / L2 / Square (PS) / LB / LT / X (Xbox)**: Fire Left (`Alpha`).
    - **Triangle / L3 / R3 (PS) / Y / L3 / R3 (Xbox)**: Fire Center Fast (`Delta`).
    - **R1 / R2 / Circle (PS) / RB / RT / B (Xbox)**: Fire Right (`Omega`).
    - **Cross (PS) / A (Xbox)**: Smart Nearest / Start / Confirm.
    - **Options (PS) / Menu (Xbox)**: Pause / Resume.
    - Includes CoreHaptics controller rumble and wave-reactive PS5 DualSense light bar colors.

## Building & Running

### Build the Standalone `.app` Bundle
```zsh
./bundle_app.sh
open "Missile Command.app"
```

### Run Unit Tests
```zsh
swift test
```
