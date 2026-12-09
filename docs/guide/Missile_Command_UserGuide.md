---
title: Missile Command
subtitle: macOS Native Edition, version 1.3
cover: ../10_title_micro.png
cover_alt: The BBC Micro title page
palette: 7A3300 D0601A FCE8DB
---
A native macOS recreation of Atari’s 1980 arcade classic Missile Command, built in Swift with AppKit, Metal, AVFoundation, GameController and CoreHaptics — zero external dependencies.

You defend six cities from waves of incoming missiles with three anti-missile batteries, aiming each shot so its blast catches the warheads before they land. The game is played in a fixed 4:3 picture over a strip of twelve red BBC Micro function keys, in the realistic **Hi-Res** picture or as a crisp 8-bit **BBC Micro** picture.

# Gallery

| ![Title page (Hi-Res)](../00_title.png) | ![BBC Micro title page](../10_title_micro.png) |
|---|---|
| ![Wave 1 — Classic Atari (Hi-Res)](../02_wave1_classic.png) | ![Wave 6 on the BBC Micro](../11_micro.png) |
| ![Wave 3 — Emerald Command](../03_wave3_emerald.png) | ![Wave 6 — Crimson Horizon](../04_wave6_crimson.png) |
| ![Bonus tally](../05_bonus_tally.png) | ![Scoring page (F7)](../09_scoring.png) |

# The screen

The game fills a fixed 4:3 picture (1024 × 768) with a strip of twelve red BBC function keys under it. The window is 1024 × 832 and keeps its shape when you resize it or go full screen, with black bars round it.

- **The score line** runs along the top of the picture: **SCORE**, **HIGH** and **WAVE**.
- **Along the bottom** are the score multiplier, the wave's colour palette (Classic Atari, Emerald Command, Crimson Horizon and so on) and the score for the next bonus city.
- **The function-key strip** shows what each key does now. Press the key on the keyboard or click it on the strip. A key that can't be used is dimmed; a key that is on (the page you are looking at, PLAYING, PAUSE, HI-RES) is blue.
- **The mouse pointer** always stays visible, and a click never starts a game.

# The title page

The title page shows the cities and batteries under the MISSILE COMMAND logo, **PRESS SPACE OR F1 TO PLAY** and the top three scores. Press **Space**, **Return** or **F1** to play. **F5** shows the whole high-score table, **F6** the controls and **F7** what each target is worth; press the key again or **Esc** to close the page.

In the BBC Micro picture the title is a period one: a blocky MISSILE COMMAND built from 8 × 8 character cells in MODE 2 colours, with the page's text in the BBC font.

![The Controls page (F6)](../08_controls.png)

# Pausing

**F2**, **Esc** or **P** pauses the game and shows a plain **PAUSED** screen. **F2**, **Esc** or **F1** (RESUME) carries on; **F11** goes back to the title page. You can change the control with **F8**, and the mouse fire mode with **F9**, while paused.

# Features
- **Authentic 1980 Arcade Gameplay (MissileCommandCore)**:
  - Three ABM batteries: **Alpha** (Left), **Delta** (Center — high-velocity fast interceptor), and **Omega** (Right), each with a 10-missile 1-2-3-4 pyramid reserve plus LOW and OUT indicators.
  - Six cities to defend, splitting MIRV ICBMs, Strategic Bombers & Killer Satellites (Wave 2+), and explosion-evading **Smart Bombs** (Wave 6+).
  - Authentic score multipliers (1× up to 6×), end-of-wave **Bonus Points** tally, **Bonus City** every 10,000 points (banked if all 6 cities survive and restored after the wave), fast-forward doom when all cities are lost, THE END climax, and persistent Top-8 3-initial High Scores (`~/Library/Application Support/MissileCommand/highscores.json`), shown on the title page (top three) and the F5 page.
  - All 8 classic wave colour palettes cycling across waves.
- **Two Pictures** (F12):
  - **Hi-Res**: Grounded, realistic military and aerospace art with no cartoon outlines: night-time city skylines with lit windows and aviation beacons, hardened concrete silos, Patriot-style interceptors, stealth flying-wing bombers, solar-array satellites, gunmetal manoeuvring warheads, billowing fireballs, and basalt terrain under a twilight sky, with HDR bloom and dynamic lighting.
  - **BBC Micro**: Authentic integer-grid 1980 8-bit pixel sprites, an 8×8 bitmap pixel font, nearest-neighbour sampling, a jet-black sky, stepped pixel ridge terrain and crisp colour-cycling blast spheres, with a period block-letter title page in MODE 2 colours.
- **Warmer Audio**: A 48 kHz multi-waveform synth (triangle, sine, warm saw, FM pad and filtered noise) through a hall reverb, with title and game-over music an octave lower and no square waves, and softer, lower sound effects.
- **App Icon** in the realistic Hi-Res style.

# Controls

The game starts with the keyboard only. **F8** (on the title page or when paused) chooses **KEYS**, **MOUSE** or **JOYSTICK**; the choice is remembered between runs, and the mouse and the controller only play when chosen. The keyboard always works.

- **Keyboard**: Arrow keys aim (Shift for fine aim), A/Z/1 Left (**Alpha**), S/X/2 Center Fast (**Delta**), D/C/3 Right (**Omega**), Space/Return Smart Nearest / Start, F2/P/Esc Pause.
- **Mouse / Trackpad** (F8 MOUSE): Move the pointer for 1:1 aiming; Left-click fires Nearest battery (or Left **Alpha** in SILOS mode); Right-click fires fast **Delta** battery (or Right **Omega** in SILOS mode); Middle-click fires **Delta**. **F9** switches between NEAREST and SILOS on the title page or when paused, and the choice is remembered.
- **PS5 DualSense / DualShock 4 & Xbox Wireless** (F8 JOYSTICK):
  - **Left or Right Stick / D-Pad**: Smooth analog aiming or fine digital aim.
  - **L1 / L2 / Square (PS) / LB / LT / X (Xbox)**: Fire Left (**Alpha**).
  - **Triangle (PS) / Y (Xbox)**: Fire Center Fast (**Delta**).
  - **R1 / R2 / Circle (PS) / RB / RT / B (Xbox)**: Fire Right (**Omega**).
  - **Cross (PS) / A (Xbox)**: Smart Nearest / Confirm.
  - **Options (PS) / Menu (Xbox)**: Pause / Resume.
  - Includes CoreHaptics rumble and palette/damage-reactive DualSense light bar illumination.

Space, Return or F1 start a game; a click never does.

# Function keys

Press a function key on the keyboard, or click it on the strip. Keys that can't be used are dimmed; a key that is on is blue.

| Key | What | Key | What |
|---|---|---|---|
| F1 | Play (Resume when paused) | F7 | Scoring page (title page) |
| F2 | Pause | F8 | Control: KEYS / MOUSE / JOYSTICK (title page or paused) |
| F3 | Sound on/off (also M) | F9 | Mouse fire: NEAREST / SILOS (F8 on MOUSE) |
| F4 | Music on/off | F10 | Full screen (also F or ⌃⌘F) |
| F5 | High scores page (title page) | F11 | Back to the title page |
| F6 | Controls page (title page) | F12 | Hi-Res on/off (off is the BBC Micro picture; also G) |

# Installing a release
1. Download `Missile-Command-v1.3-macOS-arm64.dmg` (or the `.zip`) from the Releases page on GitHub. It needs a Mac with Apple silicon and macOS 14 or later.
2. Open the disk image and drag **Missile Command.app** into **Applications**.
3. The app is ad hoc signed, not notarised: the first time, right-click **Missile Command.app** and choose **Open** (or allow it in **System Settings › Privacy & Security**).

\pagebreak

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
./package_release.sh 1.3
```

## Regenerate Icon & Screenshots (Headless)
```
./bundle_app.sh
~/Developer/Builds/Missile_Command/.build/release/MissileCommandApp --icon assets/AppIcon.png
~/Developer/Builds/Missile_Command/.build/release/MissileCommandApp --snapshot ~/Developer/Builds/Missile_Command/snapshots
```
