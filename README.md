# Missile Command (macOS Native Edition) — v1.8

A standalone, native macOS recreation of the 1980 Atari arcade classic **Missile Command**, built in Swift with **AppKit**, **Metal**, **AVAudioEngine**, **GameController**, and **CoreHaptics** — with zero external dependencies.

The game is played in a fixed 4:3 picture over a strip of twelve red BBC Micro function keys, in realistic **Hi-Res** or as an 8-bit **BBC Micro** picture. Version **1.3** puts it in this BBC frame, with a new title page, a period BBC Micro title and a choice of keys, mouse or joystick on **F8**, while preserving the exact `MissileCommandCore` simulation.

## Gallery

| Title page | Wave 1 — Classic Atari (Hi-Res) |
|---|---|
| ![Title page](docs/00_title.png) | ![Wave 1 — Classic Atari](docs/02_wave1_classic.png) |
| **BBC Micro title page** | **Wave 6 on the BBC Micro** |
| ![BBC Micro title page](docs/10_title_micro.png) | ![Wave 6 on the BBC Micro](docs/11_micro.png) |
| **Wave 3 — Emerald Command** | **Wave 6 — Crimson Horizon** |
| ![Wave 3 — Emerald Command](docs/03_wave3_emerald.png) | ![Wave 6 — Crimson Horizon](docs/04_wave6_crimson.png) |
| **Bonus tally** | **Scoring (F7)** |
| ![Bonus tally](docs/05_bonus_tally.png) | ![Scoring (F7)](docs/09_scoring.png) |
| **Controls (F6)** | |
| ![Controls (F6)](docs/08_controls.png) | |

## Downloads

| Release | What | Files |
|---|---|---|
| **v1.8** | Controller pause button fixed (this code) | `Missile-Command-v1.8-macOS-arm64.dmg`, `Missile-Command-v1.8-macOS-arm64.zip` |
| **v1.7** | Click to start with the mouse | `Missile-Command-v1.7-macOS-arm64.dmg`, `Missile-Command-v1.7-macOS-arm64.zip` |
| **v1.6** | Clearer title page and a clean start | `Missile-Command-v1.6-macOS-arm64.dmg`, `Missile-Command-v1.6-macOS-arm64.zip` |
| **v1.5** | Remembered display | `Missile-Command-v1.5-macOS-arm64.dmg`, `Missile-Command-v1.5-macOS-arm64.zip` |
| **v1.4** | Controller pause and low-battery warning | `Missile-Command-v1.4-macOS-arm64.dmg`, `Missile-Command-v1.4-macOS-arm64.zip` |
| **v1.3** | The BBC frame and function-key strip | `Missile-Command-v1.3-macOS-arm64.dmg`, `Missile-Command-v1.3-macOS-arm64.zip` |
| **v1.2** | BBC Micro & Arcade CRT modes, realistic Modern HD art | `Missile-Command-v1.2-macOS-arm64.dmg`, `Missile-Command-v1.2-macOS-arm64.zip` |
| **v1.1** | HDR renderer release | `Missile-Command-v1.1-macOS.zip` |
| **v1.0** | First release | `Missile-Command-v1.0-macOS-arm64.dmg`, `Missile-Command-v1.0-macOS-arm64.zip` |

All are on the [Releases](../../releases) page. Download the `.dmg` (or the `.zip`), open it and drag **Missile Command.app** to **Applications**; it needs a Mac with Apple silicon and macOS 14 or later. The app is ad hoc signed, not notarised: the first time, right-click **Missile Command.app** and choose **Open** (or allow it in **System Settings › Privacy & Security**).

## What's New in v1.8

- **The controller's pause button works**: with JOYSTICK chosen on `F8`, pressing Options (or Menu) paused the game and resumed it at once, so it seemed to do nothing. Now it pauses, and a second press resumes.

## What Was New in v1.7

- **Click to start**: with MOUSE chosen on `F8`, a click on the picture now starts the game, and closes the High scores, Controls and Scoring pages. The title page says so. With KEYS or JOYSTICK, a click still does nothing.

## What Was New in v1.6

- **A clearer title page**: the lettering stands on dark panels, so the scene no longer shows through it.
- **A clean start**: the key or button that starts a game is no longer also taken as your first move or shot in it.

## What Was New in v1.5

- **The game remembers your display**: it now starts in the BBC Micro picture the first time (it always started in Hi-Res), then in whichever you last chose with `F12`.

The game is unchanged.

## What Was New in v1.4

- **Losing the controller pauses the game**, and the pause screen says when it has reconnected. `Space` or `F1` carries on with the keyboard.
- **Low-battery warning** for the controller.
- **A clearer pause screen**, showing which controls are chosen and that `F11` ends the game.

## What Was New in v1.3

- **The BBC frame**: a fixed 4:3 picture (1024 × 768) over a strip of twelve red BBC function keys. The window is 1024 × 832 and keeps its shape when resized, with black bars round it. The side panels, the grid and the in-game menus have gone.
- **Score line**: SCORE, HIGH and WAVE along the top of the picture; the score multiplier, the wave's palette name and the next bonus city along the bottom.
- **Function keys**: **F1** Play / Resume, **F2** Pause, **F3** Sound, **F4** Music, **F5** High scores, **F6** Controls, **F7** Scoring, **F8** Control, **F9** Mouse fire mode, **F10** Full screen, **F11** Title, **F12** Hi-Res on/off. Keys that can't be used are dimmed; a key that is on is blue. Click them on the strip or press them on the keyboard.
- **F8 chooses the control: KEYS, MOUSE or JOYSTICK**. Keyboard only to start with; the choice is remembered. Change it on the title page or when paused. The mouse and a controller only play when chosen.
- **F9 MOUSE: NEAREST / SILOS** sets how the mouse buttons fire (when F8 is on MOUSE), and is now remembered between runs.
- **The pointer always stays visible**, and a click never starts a game: Space, Return or F1 do.
- **A new title page** (logo, PRESS SPACE OR F1 TO PLAY, the top three scores), **High scores**, **Controls** and **Scoring** pages on F5, F6 and F7, and a plain **PAUSED** screen.
- **A period BBC Micro title**: in the BBC Micro picture the title page has a blocky MISSILE COMMAND built from 8 × 8 character cells in MODE 2 colours, with its text in the BBC font.
- **Two pictures, not three**: the Arcade CRT mode has gone; F12 switches between Hi-Res and the BBC Micro picture.
- **Fixed**: page backgrounds are solid (rectangles no longer fade at their edges), and the streaks behind the title logo have gone.
- **Smaller screenshots** (1024 px wide) in this README and the user guide.

## Key Features

- **Authentic 1980 Arcade Gameplay (`MissileCommandCore`)**:
  - Three ABM batteries: **Alpha** (Left), **Delta** (Center — high-velocity fast interceptor), and **Omega** (Right), each with a 10-missile `1-2-3-4` pyramid reserve plus `LOW` and `OUT` indicators.
  - Six cities to defend, splitting MIRV ICBMs, Strategic Bombers & Killer Satellites (Wave 2+), and explosion-evading **Smart Bombs** (Wave 6+).
  - Authentic score multipliers (`1×` up to `6×`), end-of-wave **Bonus Points** tally, **Bonus City** every 10,000 points (banked if all 6 cities survive and restored after the wave), fast-forward doom when all cities are lost, `THE END` climax, and persistent Top-8 3-initial High Scores (`~/Library/Application Support/MissileCommand/highscores.json`).
  - All 8 classic wave colour palettes cycling across waves.
- **The BBC Frame**: a fixed 4:3 picture over a strip of twelve red BBC function keys, letterboxed when the window is resized or full screen, with the score line along the top and the multiplier, wave name and next bonus city along the bottom.
- **Two Pictures** (`F12`):
  - **Hi-Res**: Grounded, realistic military/aerospace art with no cartoon outlines — night-time skylines with lit windows and aviation beacons, hardened concrete NORAD silos, Sprint/Patriot-style interceptors, stealth flying-wing bombers, solar-array satellites, gunmetal MaRV warheads, billowing thermobaric fireballs, and basalt/shale terrain under a twilight sky, with a linear-HDR Metal pipeline, bloom, ACES tone mapping and up to 6 dynamic point lights.
  - **BBC Micro**: Authentic integer-grid 1980 8-bit pixel sprites (`RetroArt.swift`), an `8×8` bitmap pixel font, nearest-neighbour sampling, a jet-black sky, stepped pixel ridge terrain and crisp colour-cycling blast spheres (no dithering), with a period block-letter title page in MODE 2 colours (`BBCTitle.swift`).
- **Title Page & Pages**: logo, PRESS SPACE OR F1 TO PLAY and the top three scores, with **High scores** (F5), **Controls** (F6) and **Scoring** (F7) pages.
- **Warmer Audio**: 48 kHz multi-waveform synth (`triangle`, `sine`, `warmSaw`, `fmPad`, filtered `noise`) + hall reverb, with octave-lower, non-square title and game-over music and softer SFX.
- **App Icon** in the realistic Hi-Res style.

## Controls

The game starts with the keyboard only. **F8** (on the title page or when paused) chooses **KEYS**, **MOUSE** or **JOYSTICK**; the choice is remembered between runs, and the mouse and the controller only play when chosen. The keyboard always works.

- **Keyboard**: Arrow keys aim (`Shift` for fine aim), `A`/`Z`/`1` Left (**Alpha**), `S`/`X`/`2` Center Fast (**Delta**), `D`/`C`/`3` Right (**Omega**), `Space`/`Return` Smart Nearest / Start, `F2`/`P`/`Esc` Pause.
- **Mouse / Trackpad** (F8 MOUSE): Move the pointer for 1:1 aiming; Left-click fires Nearest battery (or Left **Alpha** in SILOS mode); Right-click fires fast **Delta** battery (or Right **Omega** in SILOS mode); Middle-click fires **Delta**. **F9** switches between NEAREST and SILOS on the title page or when paused.
- **PS5 DualSense / DualShock 4 & Xbox Wireless** (F8 JOYSTICK):
  - **Left or Right Stick / D-Pad**: Smooth analog aiming or fine digital aim.
  - **L1 / L2 / Square (PS) / LB / LT / X (Xbox)**: Fire Left (**Alpha**).
  - **Triangle (PS) / Y (Xbox)**: Fire Center Fast (**Delta**).
  - **R1 / R2 / Circle (PS) / RB / RT / B (Xbox)**: Fire Right (**Omega**).
  - **Cross (PS) / A (Xbox)**: Smart Nearest / Confirm.
  - **Options (PS) / Menu (Xbox)**: Pause / Resume.
  - Includes CoreHaptics rumble and palette/damage-reactive DualSense light bar illumination.

Space, Return or F1 start a game. With MOUSE chosen, so does a click on the picture; with KEYS or JOYSTICK, a click never does.

The function keys (press them, or click them on the strip):

| Key | What | Key | What |
|---|---|---|---|
| `F1` | Play (Resume when paused) | `F7` | Scoring page (title page) |
| `F2` | Pause | `F8` | Control: KEYS / MOUSE / JOYSTICK (title page or paused) |
| `F3` | Sound on/off (also `M`) | `F9` | Mouse fire: NEAREST / SILOS (F8 on MOUSE) |
| `F4` | Music on/off | `F10` | Full screen (also `F` or `⌃⌘F`) |
| `F5` | High scores page (title page) | `F11` | Back to the title page |
| `F6` | Controls page (title page) | `F12` | Hi-Res on/off (off is the BBC Micro picture; also `G`) |

Keys that can't be used are dimmed; a key that is on is blue.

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
./package_release.sh 1.8
```

### Regenerate Icon & Screenshots (Headless)
```zsh
./bundle_app.sh
~/Developer/Builds/Missile_Command/.build/release/MissileCommandApp --icon assets/AppIcon.png
~/Developer/Builds/Missile_Command/.build/release/MissileCommandApp --snapshot ~/Developer/Builds/Missile_Command/snapshots
```

### In a browser

`Web` builds the same game for a web browser, from the same source: see [Web/README.md](Web/README.md). It is not part of the
Mac downloads, and the Mac app doesn't need it.

## Project Structure

| Path | What |
|---|---|
| `Sources/MissileCommandCore/` | The game: engine (`GameEngine.swift`), entities, waves (`WaveConfig.swift`), the wave colours (`ArcadePalettes.swift`), high scores |
| `Sources/MissileCommandApp/` | The Mac app: Metal renderer and shaders (`Renderer.swift`, `Shaders.swift`), the 4:3 picture and function-key strip (`BBCFrame.swift`), the BBC Micro block title (`BBCTitle.swift`), HD art (`Art.swift`), 8-bit art and pixel font (`RetroArt.swift`), sprite atlas (`Atlas.swift`), title page, pages and effects (`GameScene.swift`), audio, input, app icon and `--snapshot` |
| `Web/` | The browser version: its own shaders and settings; the rest is shared, in BBCGameKit |
| `Tests/MissileCommandCoreTests/` | The tests |
| `assets/` | The app icon |
| `docs/` | The gallery pictures, and `guide/` (the user guide's source) |
| `bundle_app.sh`, `run_tests.sh`, `package_release.sh` | Build the app, run the tests, make the release downloads |
