---
title: Missile Command
subtitle: macOS Native Edition — Version 1.8
cover: ../02_wave1_classic.png
cover_alt: Missile Command Wave 1 in Hi-Res
palette: 7A3300 D0601A FCE8DB
---
Defend six cities from waves of incoming ICBMs, splitting MIRVs, stealth bombers, satellites, and smart bombs using three anti-missile batteries — timing every blast so its shockwave intercepts the warheads before impact.

Play in the grounded **2027 Hi-Res** aerospace edition with lit night-time skylines and billowing fireballs, or switch live (**F12**) to the crisp **BBC Micro** 8-bit pixel picture. Supports keyboard, mouse, and DualSense / Xbox game controllers.

# Background

Atari's 1980 arcade masterpiece **Missile Command** turned simple cursor-and-blast defence into unforgettable cold-war tension. Knowing which silo to fire from — and when to conserve interceptors — is everything.

This native macOS edition faithfully recreates the three-battery pyramid system, splitting MIRVs, escalating smart bombs, and eight classic wave palettes inside the standard BBC function-key frame, with responsive mouse, keyboard, and dual-stick controller support.

# Gallery

| ![Title page (Hi-Res)](../00_title.png) | ![BBC Micro title page](../10_title_micro.png) |
|---|---|
| ![Wave 1 — Classic Atari (Hi-Res)](../02_wave1_classic.png) | ![Wave 6 on the BBC Micro](../11_micro.png) |
| ![Wave 3 — Emerald Command](../03_wave3_emerald.png) | ![Wave 6 — Crimson Horizon](../04_wave6_crimson.png) |
| ![Bonus tally](../05_bonus_tally.png) | ![Scoring page (F7)](../09_scoring.png) |

# How to Play

- **Goal:** Protect your **six cities** using three anti-missile batteries — **Alpha** (left), **Delta** (centre, fast interceptor), and **Omega** (right). Each battery starts each wave with **10 interceptors** arranged in a 1-2-3-4 pyramid (`LOW` and `OUT` indicators warn when reserves fall).
- **Escalating Threats:** Splitting **MIRV ICBMs**, **Strategic Bombers** and **Killer Satellites** (from Wave 2), and explosion-evading **Smart Bombs** (from Wave 6).
- **Multipliers & Bonus Cities:** Score multipliers climb from **1× up to 6×** on higher waves. Remaining cities and unused interceptors tally bonus points at wave end. Earn a **Bonus City** every **10,000 points** (banked if all 6 cities survive and restored after the wave).
- **Color Palettes:** Eight classic wave palettes cycle automatically across waves — including *Classic Atari*, *Emerald Command*, and *Crimson Horizon*.

![The Controls page (F6)](../08_controls.png)

\pagebreak

# The Screen & Function Keys

The game fills a fixed **4:3 picture (1024 × 768)** above a strip of twelve red BBC function keys, inside an aspect-locked window that letterboxes cleanly in full screen.

- **Top bar:** your **SCORE** (left), the **HIGH** score (centre), and the current **WAVE** (right).
- **Bottom bar:** active score multiplier (left), current wave palette name (centre), and next bonus-city threshold (right).
- **Function-key strip:** press a function key or click it directly. Blue keys are active; dimmed keys are unavailable right now. The arrow cursor always stays visible. Clicking the picture starts a game only when **MOUSE** is chosen with F8.

## Function Keys

| Key | What It Does |
|---|---|
| F1 | **PLAY** from the title screen; **RESUME** when paused |
| F2 | **PAUSE** and resume gameplay |
| F3 | **SOUND** effects on / off (also **M**) |
| F4 | **MUSIC** on / off |
| F5 | **HI-SCORES:** view the top 8 scores (title screen) |
| F6 | **CONTROLS:** view keyboard, mouse, and controller bindings (title screen) |
| F7 | **SCORING:** view target values and wave rules (title screen) |
| F8 | **CONTROL:** switch between **KEYS**, **MOUSE**, and **JOYSTICK** (title screen or paused) |
| F9 | **MOUSE FIRE:** switch between **NEAREST** and **SILOS** (when F8 = MOUSE) |
| F10 | **FULLSCRN:** toggle full screen (also **F** or **⌃⌘F**) |
| F11 | **END GAME / TITLE:** end the current run and return to the title screen |
| F12 | **HI-RES:** switch live between **2027 Hi-Res** and **BBC Micro** modes (also **G**) |

\pagebreak

# Controls & Game Controllers

The keyboard always works. On the title screen or while paused, press **F8** to choose **KEYS**, **MOUSE**, or **JOYSTICK** (DualSense / Xbox). Your control and **F9** mouse-mode preferences are remembered between launches. If a controller disconnects or runs flat mid-game, **Missile Command pauses automatically** — reconnect to resume on controller, or keep playing on keyboard. A non-blocking low-battery banner appears when charge drops to **20% or below**. You can also pause or end a game from the **Game** menu in the macOS menu bar.

| Action | Keyboard | Mouse / Trackpad (F8 MOUSE) | DualSense / Xbox (F8 JOYSTICK) |
|---|---|---|---|
| Start | Space, Return, or F1 | Click the picture | ✕ / A |
| Aim | Arrows (Shift for fine aim) | 1:1 pointer tracking | Left or right stick / D-pad |
| Fire Left (Alpha) | A, Z, or 1 | Left-click (SILOS mode) | L1, L2, or □ / LB, LT, or X |
| Fire Centre Fast (Delta) | S, X, or 2 | Right-click (NEAREST) or middle-click | △ / Y |
| Fire Right (Omega) | D, C, or 3 | Right-click (SILOS mode) | R1, R2, or ○ / RB, RT, or B |
| Smart Nearest | Space or Return | Left-click (NEAREST mode) | ✕ / A |
| Pause / Resume | F2, Esc, or P | — | Options / Menu |

# Display, Audio & Saves

- **Display Modes:** Press **F12** (or **⌘G**) at any time to switch between **Hi-Res** (realistic night-time skylines, hardened concrete silos, Patriot-style interceptors, stealth bombers, HDR bloom, dynamic lighting) and **BBC Micro** (integer-grid 8-bit sprites, jet-black sky, stepped pixel ridges, colour-cycling blast spheres, MODE 2 block title). The first time you play, the game starts in the BBC Micro picture; after that it starts in whichever you used last.
- **Audio:** 48 kHz multi-waveform synthesis (triangle, sine, warm saw, FM pad, and filtered noise) through hall reverb, tuned warmer and an octave lower with no square waves.
- **High Scores:** Top 8 scores with 3-letter initials are saved automatically to `~/Library/Application Support/MissileCommand/highscores.json`.

# Credits

- **Original game:** *Missile Command* (1980) by **Dave Theurer** / **Atari**.
- **macOS Edition:** Native Swift, AppKit, Metal, AVFoundation, GameController, and CoreHaptics build with zero external runtime dependencies.
