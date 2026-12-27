import AppKit
import BBCController
import BBCFrame
import simd
import MissileCommandCore

protocol GameSceneHost: AnyObject {
    func toggleFullscreen()
    func quitApp()
}

struct Banner {
    var title: String
    var subtitle: String
    var time: Double
    var duration: Double
    var tint: RGBA
}

extension ColorRGBA {
    var tint: RGBA { color(r, g, b, a) }
}

/// Drives MissileCommandCore.GameEngine, effects, audio and HUD, and builds each rendered frame.
final class GameScene {
    /// The title page's extra pages, on F5, F6 and F7.
    enum Page { case none, scores, controls, scoring }

    let atlas: Atlas
    let renderer: Renderer
    let audio: AudioEngine
    let input: InputManager
    let effects = Effects()
    let engine: GameEngine
    weak var host: GameSceneHost?

    var displayMode: RenderDisplayMode = .modern
    private var paused = false
    private var time = 0.0
    private var accumulator = 0.0
    private let fixedStep = 1.0 / 120.0

    // The 1024 x 768 play field fills the 4:3 picture, one world unit to a picture point. The score line along the
    // top (44 points) covers the sky where the missiles come in, above the highest the crosshair can go; the
    // 24-point band along the bottom covers only bare ground, below the silos' missile stocks.
    private let viewWorldHeight = Float(Playfield.height)
    private let cam = SIMD2<Float>(Float(Playfield.width / 2), Float(Playfield.height / 2))
    private var viewPoints = CGSize(width: 1024, height: 768)
    private var pixelHeight: Float = 1536

    private var banner: Banner?
    private var fade: Float = 0
    private var gameOverTime = 0.0
    private var muted = false
    private var lastPhaseKey = ""
    /// Set when F11 sends a game to the initials, so it goes straight on to the title page after them.
    private var abandoned = false
    /// F8: keyboard only (the default), or the mouse or a joystick as well; kept between runs.
    let controllerSession: BBCControllerSession
    private var controlMode: ControlMode { controllerSession.mode }
    private var musicOn = true
    private let musicVolumeOn: Double
    private var page: Page = .none
    /// The function-key strip's place in the host view (points, y up), the view's size, and the key under the mouse.
    var stripRect: CGRect = .zero
    var hostViewSize: CGSize = .zero
    var stripHover: Int?

    init(renderer: Renderer, audio: AudioEngine, input: InputManager) {
        self.renderer = renderer
        self.atlas = renderer.atlas
        self.audio = audio
        self.input = input
        self.controllerSession = BBCControllerSession(monitor: input.controllerMonitor, allowedModes: [.keys, .mouse, .joystick])
        input.setDevices(mouse: controllerSession.isMouseActive, controller: controllerSession.isJoystickActive)
        self.engine = GameEngine()
        musicVolumeOn = audio.musicVolume
        // F9: what the mouse buttons fire (only with the mouse on F8); kept between runs.
        input.mouseFireMode = MouseFireMode(rawValue: UserDefaults.standard.integer(forKey: "mouseFireMode")) ?? .smartNearest
        renderer.setEmptyField()
        audio.startSong(Song.title, loop: true)
    }

    private var isRetro: Bool { displayMode == .micro }
    private var useCrispGlow: Float { isRetro ? 0 : 1 }
    private func font(_ hd: FontStyle) -> FontStyle { isRetro ? .pixel : hd }
    private func fontSize(_ hdSize: Float) -> Float { isRetro ? hdSize * 0.62 : hdSize }

    /// Converts engine Y-down coordinate to Y-up renderer world coordinate.
    @inline(__always) private func w(_ p: Vec2) -> SIMD2<Float> {
        SIMD2(Float(p.x), Float(Playfield.height - p.y))
    }

    /// A point in the picture (points, y up) in the engine's play field (y down).
    private func viewPointToLogical(_ p: CGPoint) -> Vec2? {
        let s = Double(viewPoints.height) / Double(viewWorldHeight)
        guard s > 0.01 else { return nil }
        let x = Double(cam.x) + (Double(p.x) - Double(viewPoints.width) / 2) / s
        let yUp = Double(cam.y) + (Double(p.y) - Double(viewPoints.height) / 2) / s
        return Vec2(x, Playfield.height - yUp)
    }

    private var palette: ArcadePalette { engine.currentPalette }
    private var isTitle: Bool { if case .title = engine.phase { return true }; return false }
    private var isEntry: Bool { if case .highScoreEntry = engine.phase { return true }; return false }
    /// In a game (paused or not), between the title page and the initials.
    private var inGame: Bool { !isTitle && !isEntry }
    /// The phases the engine can pause in.
    private var canPause: Bool {
        switch engine.phase {
        case .waveIntro, .playing, .fastForwardDoom, .waveClearDelay, .bonusTally: return true
        default: return false
        }
    }

    // MARK: - Commands

    func startGame() {
        controllerSession.clearPauseBanner()
        input.dropStartKeys()
        engine.startNewGame()
        effects.reset()
        fade = 0
        paused = false
        page = .none
        abandoned = false
        audio.startSong(nil, loop: false)
        audio.flyerOn = false
        audio.smartBombOn = false
        banner = Banner(title: "WAVE \(engine.wave)",
                        subtitle: "\(engine.currentMultiplier)× SCORE  ·  \(palette.name.uppercased())",
                        time: 0, duration: 2.0, tint: palette.hudAccent.tint)
        lastPhaseKey = ""
    }

    private func returnToTitle() {
        controllerSession.clearPauseBanner()
        engine.returnToTitle()
        paused = false
        page = .none
        abandoned = false
        effects.reset()
        banner = nil
        audio.flyerOn = false
        audio.smartBombOn = false
        audio.startSong(Song.title, loop: true)
        fade = 0
    }

    func pauseIfPlaying() {
        if canPause, !paused, !engine.isPaused {
            engine.togglePause()
            paused = true
            audio.flyerOn = false
            audio.smartBombOn = false
            input.clearAll()
        }
    }

    private func resume() {
        guard paused else { return }
        controllerSession.clearPauseBanner()
        if engine.isPaused { engine.togglePause() }
        paused = false
    }

    /// F11: leaves the game for the title page, by way of the initials if the score makes the table.
    private func abandonGame() {
        controllerSession.clearPauseBanner()
        paused = false
        if case .gameOverScreen = engine.phase {
            returnToTitle()
            return
        }
        engine.abandonGame()
        effects.reset()
        banner = nil
        audio.flyerOn = false
        audio.smartBombOn = false
        if isEntry {
            abandoned = true
            watchPhase()
        } else {
            returnToTitle()
        }
    }

    func toggleMute() {
        muted.toggle()
        audio.masterMuted = muted
    }

    func toggleMusic() {
        musicOn.toggle()
        audio.musicVolume = musicOn ? musicVolumeOn : 0
    }

    /// F12: Hi-Res or the BBC Micro picture.
    func cycleDisplayMode() {
        displayMode = displayMode == .modern ? .micro : .modern
        UserDefaults.standard.set(displayMode.rawValue, forKey: "displayMode")
    }

    /// The display to start in: Classic the first time the game is run, then the one last chosen.
    func restoreDisplayMode() {
        displayMode = (UserDefaults.standard.object(forKey: "displayMode") as? Int).flatMap(RenderDisplayMode.init(rawValue:)) ?? .micro
    }

    /// F9: what the mouse buttons fire.
    func toggleMouseFireMode() {
        input.mouseFireMode = input.mouseFireMode == .smartNearest ? .threeButtonSilos : .smartNearest
        UserDefaults.standard.set(input.mouseFireMode.rawValue, forKey: "mouseFireMode")
    }

    private var mouseFireWord: String { input.mouseFireMode == .smartNearest ? "NEAREST" : "SILOS" }

    // MARK: - Function keys

    /// The twelve keys on the strip, as they stand now.
    func stripKeys() -> [StripKey] {
        let settings = isTitle || paused
        let f8Active = settings && controllerSession.canToggleF8
        let f8State: StripKey.State = f8Active ? (controllerSession.f8IsHighlighted ? .on : .normal) : .dim
        return [
            StripKey(label: "F1", title: isTitle ? "PLAY" : (paused ? "RESUME" : "PLAYING"),
                     state: settings ? .normal : (isEntry ? .dim : .on)),
            StripKey(label: "F2", title: "PAUSE", status: paused ? "ON" : "",
                     state: paused ? .on : (canPause ? .normal : .dim)),
            StripKey(label: "F3", title: "SOUND", status: muted ? "OFF" : "ON"),
            StripKey(label: "F4", title: "MUSIC", status: musicOn ? "ON" : "OFF"),
            StripKey(label: "F5", title: "HI-SCORES", state: isTitle ? (page == .scores ? .on : .normal) : .dim),
            StripKey(label: "F6", title: "CONTROLS", state: isTitle ? (page == .controls ? .on : .normal) : .dim),
            StripKey(label: "F7", title: "SCORING", state: isTitle ? (page == .scoring ? .on : .normal) : .dim),
            StripKey(label: "F8", title: "CONTROL", status: controllerSession.mode.title, state: f8State),
            StripKey(label: "F9", title: "MOUSE", status: mouseFireWord,
                     state: settings && controlMode == .mouse ? .normal : .dim),
            StripKey(label: "F10", title: "FULLSCRN"),
            StripKey.endGame(isActiveGame: inGame, state: inGame ? .normal : .dim),
            StripKey(label: "F12", title: "HI-RES", status: isRetro ? "OFF" : "ON", state: isRetro ? .normal : .on),
        ]
    }

    /// A function key pressed, or its button on the strip clicked (1-12).
    func pressKey(_ f: Int) {
        let keys = stripKeys()
        guard (1 ... 12).contains(f), keys[f - 1].state != .dim else { return }
        switch f {
        case 1:
            if isTitle { audio.menuSelect(); startGame() } else if paused { resume() }
        case 2: if paused { resume() } else { pauseIfPlaying() }
        case 3: toggleMute()
        case 4: toggleMusic()
        case 5: page = page == .scores ? .none : .scores; audio.menuMove()
        case 6: page = page == .controls ? .none : .controls; audio.menuMove()
        case 7: page = page == .scoring ? .none : .scoring; audio.menuMove()
        case 8:
            controllerSession.cycleMode()
            input.setDevices(mouse: controllerSession.isMouseActive, controller: controllerSession.isJoystickActive)
            audio.menuMove()
        case 9: toggleMouseFireMode(); audio.menuMove()
        case 10: host?.toggleFullscreen()
        case 11: abandonGame()
        case 12: cycleDisplayMode()
        default: break
        }
    }

    // MARK: - Update

    func update(dt rawDt: Double, viewPoints: CGSize, pixelHeight: CGFloat) {
        let dt = min(rawDt, 0.1)
        self.viewPoints = viewPoints
        self.pixelHeight = Float(pixelHeight)
        time += dt
        fade = min(1, fade + Float(dt) * 1.8)

        let ctrlTick = controllerSession.tick(
            dt: dt,
            isPlaying: canPause && !paused,
            isPaused: paused,
            allowBatteryPopup: !isTitle && !isEntry
        )
        if ctrlTick.shouldAutoPause { pauseIfPlaying() }
        input.setDevices(mouse: controllerSession.isMouseActive, controller: controllerSession.isJoystickActive)
        for (code, f) in KeyStrip.fKeyCodes where input.wasPressed(code) { pressKey(f) }
        if input.wasPressed(InputManager.K.m) && !isEntry { toggleMute() }
        if input.wasPressed(InputManager.K.g) && !isEntry { cycleDisplayMode() }
        if input.wasPressed(InputManager.K.f) && !isEntry { host?.toggleFullscreen() }

        if paused {
            updatePaused()
        } else {
            switch engine.phase {
            case .title:
                updateTitle(dt)
            case .highScoreEntry:
                updateEntry()
            case .gameOverScreen:
                stepEngine(dt)
                gameOverTime += dt
                if gameOverTime > 3.5 || input.wasPressed(InputManager.K.space) || input.wasPressed(InputManager.K.enter) {
                    gameOverTime = 0
                    returnToTitle()
                }
            default:
                updatePlaying(dt)
            }
        }

        if var b = banner {
            b.time += dt
            banner = b.time < b.duration ? b : nil
        }
        effects.update(dt: Float(dt))
        input.updateLightBar(palette: palette, cityHitFlash: engine.cityHitFlash, active: inGame && !paused)
        input.endFrame()
    }

    private func updateTitle(_ dt: Double) {
        stepEngine(dt)
        let m = input.menu()
        // A click counts only with MOUSE chosen on F8.
        if page != .none, m.back || input.mouseClicked { page = .none; audio.menuMove(); return }
        if m.confirm || input.mouseClicked {
            audio.menuSelect()
            startGame()
        }
    }

    private func updatePaused() {
        audio.flyerOn = false
        audio.smartBombOn = false
        let m = input.menu()
        // The drop-out screen offers Space for the keys
        if m.pause || m.back || input.consumeControllerPauseEdge() || (controllerSession.pauseBanner == .disconnected && m.confirm) { resume() }
    }

    private func updateEntry() {
        for ch in input.typedCharacters where ch.isLetter || ch.isNumber || ch == " " {
            engine.highScoreTypeChar(ch)
            audio.menuMove()
        }
        if input.wasPressed(InputManager.K.delete) { engine.highScoreBackspace(); audio.menuMove() }
        let m = input.menu()
        if m.up { engine.highScoreMoveChar(delta: 1); audio.menuMove() }
        if m.down { engine.highScoreMoveChar(delta: -1); audio.menuMove() }
        if m.left { engine.highScorePrevSlot(); audio.menuMove() }
        if m.right { engine.highScoreNextSlot(); audio.menuMove() }
        if input.wasPressed(InputManager.K.enter) || input.wasPressed(InputManager.K.keypadEnter) {
            engine.highScoreNextSlot()
            audio.menuSelect()
        } else if m.confirm && !input.wasPressed(InputManager.K.space) {
            engine.highScoreNextSlot()
            audio.menuSelect()
        }
        // A game left with F11 goes straight back to the title page once the initials are in.
        if abandoned, case .gameOverScreen = engine.phase { returnToTitle() }
    }

    private func updatePlaying(_ dt: Double) {
        let m = input.menu()
        if m.pause || input.consumeControllerPauseEdge() {
            pauseIfPlaying()
            return
        }
        input.sampleGameplay(engine: engine, dt: dt, viewToLogical: viewPointToLogical)
        stepEngine(dt)
        if engine.isPaused { return }

        let activePlay: Bool
        if case .playing = engine.phase { activePlay = true } else { activePlay = false }
        audio.flyerOn = activePlay && engine.hasActiveFlyer
        audio.flyerPan = Double(engine.flyerPan)
        audio.smartBombOn = activePlay && engine.hasActiveSmartBomb
        audio.smartBombPan = Double(engine.smartBombPan)
        if case .gameOverScreen = engine.phase { gameOverTime = 0 }
    }

    private func stepEngine(_ dt: Double) {
        accumulator += dt
        var steps = 0
        while accumulator >= fixedStep && steps < 12 {
            engine.update(dt: fixedStep)
            harvestSparks()
            accumulator -= fixedStep
            steps += 1
        }
        if steps == 12 { accumulator = 0 }

        if displayMode == .modern {
            for c in engine.cities where !c.alive && !isTitle {
                effects.smokePlume(at: w(c.position) + SIMD2(0, 8), dt: Float(dt))
            }
        }

        handleSounds(engine.drainSoundEvents())
        handleHaptics(engine.drainHapticEvents())
        watchPhase()
    }

    private func harvestSparks() {
        var clusters: [String: (SIMD2<Float>, RGBA, Int)] = [:]
        for s in engine.sparks where s.age <= fixedStep + 1e-6 {
            let key = "\(Int(s.pos.x / 10)),\(Int(s.pos.y / 10))"
            let wp = w(s.pos)
            let tc = s.color.tint
            if var c = clusters[key] { c.2 += 1; clusters[key] = c } else { clusters[key] = (wp, tc, 1) }
        }
        for (_, c) in clusters {
            if c.2 >= 18 {
                effects.explosion(at: c.0, size: 1.0, tint: c.1, debris: 8, gravity: 240)
            } else if c.2 >= 7 {
                effects.explosion(at: c.0, size: 0.48, tint: c.1, debris: 3, gravity: 200)
            } else {
                effects.sparks(at: c.0, normal: SIMD2(0, 1), count: max(4, c.2), tint: c.1, speed: 190)
            }
        }
    }

    private func watchPhase() {
        let key: String
        switch engine.phase {
        case .title: key = "title"
        case .waveIntro: key = "intro-\(engine.wave)"
        case .playing: key = "playing-\(engine.wave)"
        case .fastForwardDoom: key = "doom"
        case .waveClearDelay: key = "delay"
        case .bonusTally: key = "tally-\(engine.wave)"
        case .gameOverBlast: key = "blast"
        case .highScoreEntry: key = "entry"
        case .gameOverScreen: key = "over"
        }
        guard key != lastPhaseKey else { return }

        switch engine.phase {
        case .waveIntro:
            banner = Banner(title: "WAVE \(engine.wave)",
                            subtitle: "\(engine.currentMultiplier)× SCORE  ·  \(palette.name.uppercased())",
                            time: 0, duration: 1.9, tint: palette.hudAccent.tint)
        case .fastForwardDoom:
            banner = Banner(title: "DEFENSE BREACHED", subtitle: "ALL CITIES LOST", time: 0, duration: 1.6, tint: color(1, 0.28, 0.25))
        case .highScoreEntry, .gameOverScreen:
            if !lastPhaseKey.hasPrefix("over") && !lastPhaseKey.hasPrefix("entry") {
                audio.startSong(Song.gameOver, loop: false)
                audio.flyerOn = false
                audio.smartBombOn = false
            }
        default:
            break
        }
        lastPhaseKey = key
    }

    private func handleSounds(_ events: [GameSoundEvent]) {
        for e in events {
            switch e {
            case let .siloLaunch(slot, pan): audio.siloLaunch(slot, pan: Double(pan))
            case let .explosion(intensity, pan): audio.explosion(intensity: intensity, pan: Double(pan))
            case let .cityDestroyed(pan):
                audio.cityDestroyed(pan: Double(pan))
                effects.shake = max(effects.shake, 10)
                effects.screenFlash = color(1, 0.22, 0.14) * 0.4
            case let .siloDestroyed(pan):
                audio.siloDestroyed(pan: Double(pan))
                effects.shake = max(effects.shake, 8)
            case .waveStart: audio.waveStart()
            case .lowAmmo: audio.lowAmmo()
            case .emptySilo: audio.emptySilo()
            case let .bonusMissileTick(i): audio.bonusMissileTick(i)
            case let .bonusCityTick(i): audio.bonusCityTick(i)
            case .bonusCityAwarded:
                audio.bonusCityAwarded()
                banner = Banner(title: "BONUS CITY AWARDED", subtitle: "+10,000 THRESHOLD", time: 0, duration: 2.0, tint: color(0.45, 1, 0.65))
            case .gameOverBlast:
                audio.gameOverBlast()
                effects.shake = 18
                effects.screenFlash = color(1, 0.35, 0.18) * 0.65
            case .smartBombAlert: audio.smartBombAlert()
            }
        }
    }

    private func handleHaptics(_ events: [HapticEvent]) {
        for e in events {
            switch e {
            case let .launch(slot): input.rumble(intensity: slot == .center ? 0.42 : 0.28, sharpness: 0.72, duration: 0.06)
            case let .explosion(k): input.rumble(intensity: min(0.85, max(0.2, k * 0.55)), sharpness: 0.35, duration: 0.12)
            case .cityHit: input.rumble(intensity: 0.95, sharpness: 0.45, duration: 0.28)
            case .gameOver: input.rumble(intensity: 1.0, sharpness: 0.25, duration: 0.55)
            }
        }
    }

    // MARK: - Frame Building

    func buildFrame(_ frame: FrameData) {
        frame.reset()
        let W = Float(viewPoints.width), H = Float(viewPoints.height)
        let viewH = viewWorldHeight, viewW = viewH * W / max(1, H)
        var shakeOff = SIMD2<Float>(0, 0)
        let shake = max(effects.shake, Float(engine.screenShake) * 0.55)
        if shake > 0 { shakeOff = SIMD2(effects.r(-1, 1), effects.r(-1, 1)) * shake * 0.55 }
        let c = cam + shakeOff
        frame.worldXform = SIMD4(c.x, c.y, 2 / viewW, 2 / viewH)
        frame.hudXform = SIMD4(W / 2, H / 2, 2 / W, 2 / H)
        frame.terrain = backdropUniforms(cam: c, viewW: viewW, viewH: viewH)

        var world = SpriteBatch(atlas: atlas)
        var hud = SpriteBatch(atlas: atlas)
        drawField(into: &world)
        effects.draw(into: &world, isRetro: isRetro)

        if isTitle {
            drawTitle(into: &hud, W: W, H: H)
        } else if isEntry {
            drawInitials(into: &hud, W: W, H: H)
        } else {
            drawCenterPhaseOverlays(into: &hud, W: W, H: H)
            drawHUD(into: &hud, W: W, H: H)
            if paused { drawPaused(into: &hud, W: W, H: H) }
        }
        if controllerSession.showLowBatteryBanner {
            BBCOverlay.drawLowBatteryBanner(
                percent: controllerSession.lowBatteryToastPercent,
                time: time,
                viewWidth: W,
                viewHeight: H,
                into: &hud
            )
        }
        frame.world = world.items
        frame.hud = hud.items
        if stripRect.width > 0, hostViewSize.width > 0 {
            var strip = SpriteBatch(atlas: atlas)
            KeyStrip.draw(stripKeys(), into: &strip, strip: stripRect, hover: stripHover)
            frame.overlay = strip.items
            let vw = Float(hostViewSize.width), vh = Float(hostViewSize.height)
            frame.overlayXform = SIMD4(vw / 2, vh / 2, 2 / vw, 2 / vh)
        }
        let bloomAmt: Float = displayMode == .modern ? 0.42 : 0.0
        frame.composite.a = SIMD4(Float(displayMode.rawValue), bloomAmt, Float(time), fade)
        frame.composite.flash = effects.screenFlash
    }

    private func backdropUniforms(cam c: SIMD2<Float>, viewW: Float, viewH: Float) -> TerrainUniforms {
        let pal = palette
        var u = TerrainUniforms()
        u.cam = SIMD4(c.x, c.y, viewW, viewH)
        u.params = SIMD4(Float(time), isRetro ? 1.0 : 0.0, viewH / max(1, pixelHeight), Float(engine.wave) * 1.4)
        u.level = SIMD4(Float(Playfield.width), Float(Playfield.height), Float(engine.wave), Float(engine.cityHitFlash))

        u.skyTop = pal.sky.tint
        u.skyBottom = lerp(pal.sky.tint, pal.cityAccent.tint, 0.18)
        u.rockA = pal.ground.tint
        u.rockB = pal.groundHighlight.tint
        u.rockC = pal.cityPrimary.tint
        u.edge = pal.hudAccent.tint
        u.cave = color(0.020, 0.024, 0.038)
        u.planet = lerp(pal.cityAccent.tint, color(0.4, 0.65, 1.0), 0.4)

        var lights: [(SIMD4<Float>, SIMD4<Float>)] = []
        let cycle = pal.explosionCycle
        for exp in engine.explosions.prefix(4) {
            let p = w(exp.pos)
            let idx = Int(exp.age * 16) % max(1, cycle.count)
            let col = cycle[idx].tint
            let k = Float(sin(exp.normalizedLife * .pi))
            lights.append((SIMD4(p.x, p.y, Float(exp.radius) * 4.5 + 80, (exp.isBig ? 2.2 : 1.35) * k), col))
        }
        for sb in engine.smartBombs.prefix(1) {
            let p = w(sb.pos)
            lights.append((SIMD4(p.x, p.y, 130, 0.9), color(1, 0.35, 0.95)))
        }
        for pm in engine.playerMissiles.prefix(1) {
            let p = w(pm.pos)
            lights.append((SIMD4(p.x, p.y, 110, 0.8), pal.playerTrail.tint))
        }
        for l in effects.lights {
            let k = l.life / l.maxLife
            lights.append((SIMD4(l.p.x, l.p.y, l.radius, l.intensity * k * k), l.color))
        }
        for (i, l) in lights.prefix(6).enumerated() { u.setLight(i, pos: l.0, col: l.1) }
        return u
    }

    // MARK: - Field Drawing

    private func drawField(into b: inout SpriteBatch) {
        let pal = palette
        let t = Float(time)

        if isRetro {
            // Crisp 1980 BBC Micro / Atari Arcade sprites
            let cityCol = pal.cityPrimary.tint
            let winCol = pal.cityAccent.tint
            for city in engine.cities {
                let p = w(city.position)
                if city.alive {
                    b.sprite("retro_cityIntact", x: p.x, y: p.y + 20, w: 68, h: 40, color: cityCol)
                    b.sprite("retro_cityWindowGlow", x: p.x, y: p.y + 20, w: 68, h: 40, color: winCol)
                } else {
                    b.sprite("retro_cityRuined", x: p.x, y: p.y + 14, w: 68, h: 28)
                }
            }

            for silo in engine.silos {
                let p = w(silo.position)
                if silo.alive {
                    b.sprite("retro_siloIntact", x: p.x, y: p.y + 4, w: 62, h: 28)
                    let rowCounts = [1, 2, 3, 4]
                    var idx = 0
                    for (row, count) in rowCounts.enumerated() {
                        let ry = p.y - 14 - Float(row) * 14
                        for col in 0..<count {
                            if idx < silo.ammo {
                                let rx = p.x + (Float(col) - Float(count - 1) * 0.5) * 12.0
                                b.sprite("retro_abmStock", x: rx, y: ry, w: 10, h: 16)
                            }
                            idx += 1
                        }
                    }
                    if silo.ammo == 0 {
                        b.text("OUT", x: p.x, y: p.y - 68, size: 10, style: .pixel, align: .center, color: color(1, 0.25, 0.25))
                    } else if silo.isLowAmmo && Int(silo.lowFlashTimer * 6) % 2 == 0 {
                        b.text("LOW", x: p.x, y: p.y - 68, size: 10, style: .pixel, align: .center, color: color(1, 0.9, 0.2))
                    }
                } else {
                    b.sprite("retro_siloRuined", x: p.x, y: p.y + 3, w: 62, h: 28)
                    b.text("DESTROYED", x: p.x, y: p.y - 40, size: 8, style: .pixel, align: .center, color: color(1, 0.25, 0.25))
                }
            }

            let enemyCol = pal.enemyTrail.tint
            for icbm in engine.enemyMissiles {
                let o = w(icbm.origin), p = w(icbm.pos)
                b.segment("white", from: o, to: p, thickness: 2.8, color: enemyCol)
                b.sprite("retro_icbmHead", x: p.x, y: p.y, w: 12, h: 12)
            }

            for sb in engine.smartBombs {
                let pts = sb.trailHistory.map(w)
                for i in 1..<pts.count {
                    b.segment("white", from: pts[i - 1], to: pts[i], thickness: 2.2, color: color(1, 0.35, 0.92))
                }
                let p = w(sb.pos)
                b.sprite("retro_smartBomb", x: p.x, y: p.y, w: 20, h: 20)
            }

            for flyer in engine.flyers {
                let p = w(flyer.pos)
                let flip: Float = flyer.vx < 0 ? -1 : 1
                if flyer.kind == .bomber {
                    b.sprite("retro_bomber", x: p.x, y: p.y, w: 48 * flip, h: 30)
                } else {
                    b.sprite("retro_satellite", x: p.x, y: p.y, w: 34, h: 34)
                }
            }

            let playerCol = pal.playerTrail.tint
            for pm in engine.playerMissiles {
                let o = w(pm.origin), p = w(pm.pos), tgt = w(pm.target)
                b.sprite("retro_targetMark", x: tgt.x, y: tgt.y, w: 14, h: 14, color: playerCol)
                b.segment("white", from: o, to: p, thickness: 2.8, color: playerCol)
                b.sprite("retro_abmHead", x: p.x, y: p.y, w: 12, h: 12)
            }

            let cycle = pal.explosionCycle
            for exp in engine.explosions {
                let p = w(exp.pos)
                let d = Float(exp.radius) * 2.0
                guard d > 2 else { continue }
                let idx = Int(exp.age * 16) % max(1, cycle.count)
                b.sprite("retro_explosion", x: p.x, y: p.y, w: d, h: d, color: cycle[idx].tint)
            }

            if !isTitle, case .playing = engine.phase {
                let cp = w(engine.crosshair)
                b.sprite("retro_crosshair", x: cp.x, y: cp.y, w: 26, h: 26, color: pal.crosshair.tint)
            }
            return
        }

        // Modern HD: grounded realistic nocturnal cities, concrete silos, stealth threats & billowing fireballs
        let cityCol = lerp(pal.cityPrimary.tint, color(0.84, 0.88, 0.94), 0.56)
        let winCol = lerp(pal.cityAccent.tint, color(1.0, 0.92, 0.72), 0.55)
        for city in engine.cities {
            let p = w(city.position)
            if city.alive {
                b.sprite("dot", x: p.x, y: p.y + 14, w: 68, h: 36, color: glow(winCol, 0.12))
                b.sprite("cityIntact", x: p.x, y: p.y + 21, w: 66, h: 44, color: cityCol)
                b.sprite("cityWindowGlow", x: p.x, y: p.y + 21, w: 66, h: 44, color: glow(winCol, 0.95))
            } else {
                b.sprite("cityRuined", x: p.x, y: p.y + 18, w: 66, h: 38)
                b.sprite("cityRuinGlow", x: p.x, y: p.y + 18, w: 66, h: 38, color: glow(color(1, 0.36, 0.08), 0.65 + 0.2 * sinf(t * 6 + Float(city.index))))
            }
        }

        for silo in engine.silos {
            let p = w(silo.position)
            if silo.alive {
                b.sprite("siloIntact", x: p.x, y: p.y + 5, w: 60, h: 34)
                let rowCounts = [1, 2, 3, 4]
                var idx = 0
                for (row, count) in rowCounts.enumerated() {
                    let ry = p.y - 14 - Float(row) * 14
                    for col in 0..<count {
                        if idx < silo.ammo {
                            let rx = p.x + (Float(col) - Float(count - 1) * 0.5) * 11.5
                            b.sprite("abmStock", x: rx, y: ry, w: 8.5, h: 15)
                        }
                        idx += 1
                    }
                }
                if silo.ammo == 0 {
                    b.text("OUT", x: p.x, y: p.y - 68, size: 12, style: .display, align: .center, color: color(1, 0.28, 0.25))
                } else if silo.isLowAmmo && Int(silo.lowFlashTimer * 6) % 2 == 0 {
                    b.text("LOW", x: p.x, y: p.y - 68, size: 12, style: .display, align: .center, color: color(1, 0.85, 0.25))
                }
            } else {
                b.sprite("siloRuined", x: p.x, y: p.y + 4, w: 62, h: 34)
                b.text("DESTROYED", x: p.x, y: p.y - 40, size: 10, style: .display, align: .center, color: color(0.95, 0.3, 0.25))
            }
        }

        let enemyTrailCol = pal.enemyTrail.tint
        for icbm in engine.enemyMissiles {
            let o = w(icbm.origin), p = w(icbm.pos)
            b.segment("bolt", from: o, to: p, thickness: 4.5, color: glow(enemyTrailCol, 0.35))
            b.segment("white", from: o, to: p, thickness: 1.5, color: lerp(enemyTrailCol, color(1, 0.72, 0.42), 0.35))
            let ang = atan2f(Float(-icbm.velocity.y), Float(icbm.velocity.x))
            b.sprite("icbmHead", x: p.x, y: p.y, w: 15, h: 15, rotation: ang)
        }

        for sb in engine.smartBombs {
            let pts = sb.trailHistory.map(w)
            for i in 1..<pts.count {
                let a = Float(i) / Float(max(1, pts.count))
                b.segment("bolt", from: pts[i - 1], to: pts[i], thickness: 2.8, color: glow(color(1, 0.38, 0.72), 0.55 * a))
            }
            let p = w(sb.pos)
            b.sprite("smartBombGlow", x: p.x, y: p.y, w: 30, h: 30, color: glow(color(1, 0.36, 0.72), 0.95))
            b.sprite("smartBomb", x: p.x, y: p.y, w: 20, h: 20, rotation: Float(sb.spinAngle))
        }

        for flyer in engine.flyers {
            let p = w(flyer.pos)
            let flip: Float = flyer.vx < 0 ? -1 : 1
            if flyer.kind == .bomber {
                b.sprite("bomberGlow", x: p.x, y: p.y, w: 60 * flip, h: 30, color: glow(color(1, 0.48, 0.18), 0.9))
                b.sprite("bomber", x: p.x, y: p.y, w: 56 * flip, h: 28)
            } else {
                b.sprite("satelliteGlow", x: p.x, y: p.y, w: 42, h: 42, rotation: Float(flyer.animPhase * 0.5),
                         color: glow(color(1, 0.3, 0.22), 0.95))
                b.sprite("satellite", x: p.x, y: p.y, w: 36, h: 36, rotation: Float(flyer.animPhase * 0.5))
            }
        }

        let playerTrailCol = pal.playerTrail.tint
        for pm in engine.playerMissiles {
            let o = w(pm.origin), p = w(pm.pos), tgt = w(pm.target)
            b.sprite("targetMark", x: tgt.x, y: tgt.y, w: 12, h: 12, rotation: t * 2.5, color: glow(playerTrailCol, 1.15))
            b.segment("bolt", from: o, to: p, thickness: 4.5, color: glow(playerTrailCol, 0.45))
            b.segment("white", from: o, to: p, thickness: 1.7, color: lerp(playerTrailCol, color(1, 1, 1), 0.35))
            let ang = atan2f(Float(-pm.velocity.y), Float(pm.velocity.x))
            b.sprite("abmHead", x: p.x, y: p.y, w: 14, h: 14, rotation: ang)
        }

        // Realistic billowing thermobaric fireball clouds
        for exp in engine.explosions {
            let p = w(exp.pos)
            let d = Float(exp.radius) * 2.15
            guard d > 2 else { continue }
            let life = Float(exp.normalizedLife)
            let k = Float(sin(exp.normalizedLife * .pi))
            let hotWhite = color(1.0, 0.96, 0.85)
            let amber = color(1.0, 0.58, 0.14)
            let deepFire = lerp(color(0.85, 0.18, 0.05), pal.hudPrimary.tint, 0.18)
            let outerTint = lerp(amber, deepFire, min(1, life * 1.15))

            b.sprite("dot", x: p.x, y: p.y, w: d * 1.7, h: d * 1.7, color: glow(amber, 0.28 * k))
            b.sprite("fireballCore", x: p.x, y: p.y, w: d * 1.16, h: d * 1.16, rotation: Float(exp.age * 1.1), color: glow(outerTint, 1.15 * k))
            b.sprite("fireballCore", x: p.x, y: p.y, w: d * 0.76, h: d * 0.76, rotation: Float(-exp.age * 1.8), color: glow(amber, 1.35 * k))
            b.sprite("dot", x: p.x, y: p.y, w: d * 0.38, h: d * 0.38, color: glow(hotWhite, 1.3 * (1 - life * 0.5) * k))
            if life < 0.32 {
                let fk = 1.0 - life / 0.32
                b.sprite("ring", x: p.x, y: p.y, w: d * (0.95 + 0.32 * (1 - fk)), h: d * (0.95 + 0.32 * (1 - fk)),
                         color: glow(hotWhite, 0.28 * fk))
            }
        }

        if !isTitle, case .playing = engine.phase {
            let cp = w(engine.crosshair)
            b.sprite("crosshair", x: cp.x, y: cp.y, w: 24, h: 24, color: pal.crosshair.tint)
        }
    }

    // MARK: - HUD & Overlays

    private let black = RGBA(0, 0, 0, 1)
    private let labelBlue = color(0.37, 0.82, 1.0)
    private let gold = color(1, 0.85, 0.45)
    private let grey = color(0.56, 0.64, 0.75)
    private let ink = color(0.88, 0.94, 1)

    /// The score line along the top of the picture, as on the BBC: SCORE, HIGH and WAVE, on its own black band.
    private func drawScoreLine(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = H / 768
        let style: FontStyle = isRetro ? .mono : .display
        let size = (isRetro ? 19 : 24) * s, track = (isRetro ? 1 : 3) * s
        let y = H - 32 * s
        let value = color(0.97, 0.98, 1.0)
        let score = engine.score
        h.rect(x: 0, y: H - 44 * s, w: W, h: 44 * s, color: black)
        func pair(_ label: String, _ v: String, _ x: Float, _ align: TextAlign, _ lc: RGBA) {
            let lw = h.textWidth(label + "  ", size: size, style: style, tracking: track)
            let total = lw + h.textWidth(v, size: size, style: style, tracking: track)
            let x0 = align == .left ? x : (align == .center ? x - total / 2 : x - total)
            h.text(label, x: x0, y: y, size: size, style: style, color: lc, tracking: track)
            h.text(v, x: x0 + lw, y: y, size: size, style: style, color: value, tracking: track)
        }
        pair("SCORE", String(format: "%06d", score), 32 * s, .left, labelBlue)
        pair("HIGH", String(format: "%06d", max(score, engine.highScore, engine.highScoreStore.topScore)), W / 2, .center,
             color(1.0, 0.85, 0.43))
        pair("WAVE", "\(engine.wave)", W - 32 * s, .right, labelBlue)
    }

    /// The band along the bottom of the picture, under the play field.
    private func drawBottomBand(into h: inout SpriteBatch, W: Float, H: Float) {
        h.rect(x: 0, y: 0, w: W, h: 24 * H / 768, color: black)
    }

    private func drawHUD(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = H / 768
        let pal = palette
        drawScoreLine(into: &h, W: W, H: H)
        drawBottomBand(into: &h, W: W, H: H)

        // Spare cities (bonus cities banked, waiting for a city to fall) along the bottom left.
        let citySpr = isRetro ? "retro_cityIntact" : "cityIntact"
        for i in 0..<min(engine.bonusCitiesBanked, 8) {
            h.sprite(citySpr, x: (46 + Float(i) * 36) * s, y: 12 * s, w: 30 * s, h: 20 * s, color: pal.cityPrimary.tint)
        }
        // The wave's score multiplier and colours in the middle; the next bonus city on the right.
        let style: FontStyle = isRetro ? .mono : .body
        let size: Float = (isRetro ? 12 : 14) * s
        h.text("\(engine.currentMultiplier)× SCORE   ·   \(pal.name.uppercased())", x: W / 2, y: 6 * s, size: size, style: style,
               align: .center, color: pal.hudAccent.tint, tracking: 1.5 * s)
        h.text("BONUS CITY AT \(engine.nextBonusCityScore)", x: W - 32 * s, y: 6 * s, size: size, style: style, align: .right,
               color: grey, tracking: 1.5 * s)

        if let bn = banner { drawBanner(bn, into: &h, W: W, H: H, s: s) }
    }

    private func drawCenterPhaseOverlays(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = H / 768
        let stDisp = font(.display), stMono = font(.mono)
        if case let .bonusTally(st) = engine.phase {
            h.rect(x: W / 2 - 220 * s, y: H * 0.44 - 110 * s, w: 440 * s, h: 250 * s, color: RGBA(0.02, 0.03, 0.07, 0.82))
            h.glowText("BONUS POINTS", x: W / 2, y: H * 0.44 + 92 * s, size: fontSize(32) * s, style: stDisp,
                       color: palette.hudAccent.tint, glowStrength: 0.55 * useCrispGlow, tracking: isRetro ? 0 : 4 * s)

            let my = H * 0.44 + 34 * s
            let showM = min(st.missilesCounted, 14)
            let abmSpr = isRetro ? "retro_abmStock" : "abmStock"
            for i in 0..<showM {
                h.sprite(abmSpr, x: W / 2 - 150 * s + Float(i) * 12 * s, y: my + 8 * s, w: 9 * s, h: 16 * s)
            }
            h.text("MISSILES  +\(st.missilePointsAdded)", x: W / 2 + 170 * s, y: my, size: fontSize(17) * s, style: stMono, align: .right,
                   color: color(0.45, 0.96, 1.0))

            let cy = H * 0.44 - 22 * s
            let citySpr = isRetro ? "retro_cityIntact" : "cityIntact"
            for i in 0..<st.citiesCounted {
                h.sprite(citySpr, x: W / 2 - 145 * s + Float(i) * 34 * s, y: cy + 8 * s, w: 28 * s, h: 18 * s,
                         color: palette.cityPrimary.tint)
            }
            h.text("CITIES  +\(st.cityPointsAdded)", x: W / 2 + 170 * s, y: cy, size: fontSize(17) * s, style: stMono, align: .right,
                   color: color(1, 0.88, 0.35))

            if st.phase == .bonusCityBanner {
                h.glowText("BONUS CITY RESTORED!", x: W / 2, y: H * 0.44 - 80 * s, size: fontSize(22) * s, style: stDisp,
                           color: color(0.45, 1.0, 0.65), glowStrength: 0.7 * useCrispGlow)
            }
        } else if case .gameOverBlast = engine.phase {
            h.glowText("THE END", x: W / 2, y: H * 0.52, size: fontSize(78) * s, style: stDisp, color: color(1, 0.35, 0.25), glowStrength: 0.95 * useCrispGlow, tracking: isRetro ? 0 : 10 * s)
        } else if case .gameOverScreen = engine.phase {
            h.glowText("THE END", x: W / 2, y: H * 0.52, size: fontSize(72) * s, style: stDisp, color: palette.hudPrimary.tint, glowStrength: 0.85 * useCrispGlow, tracking: isRetro ? 0 : 10 * s)
        }
    }

    private func drawBanner(_ bn: Banner, into h: inout SpriteBatch, W: Float, H: Float, s: Float) {
        let inT = Float(min(1, bn.time * 4)), outT = Float(min(1, (bn.duration - bn.time) * 3))
        let a = min(inT, outT)
        let y = H * 0.56
        h.glowText(bn.title, x: W / 2, y: y, size: fontSize(36) * s, style: font(.display), color: bn.tint * a, glowStrength: 0.55 * useCrispGlow, tracking: isRetro ? 0 : 5 * s)
        if !bn.subtitle.isEmpty {
            h.text(bn.subtitle, x: W / 2, y: y - 36 * s, size: fontSize(16) * s, style: font(.body), align: .center,
                   color: color(0.92, 0.95, 1.0) * a, tracking: isRetro ? 0 : 2.5 * s)
        }
    }

    /// The pause screen: no menu, the keys are on the strip.
    private func drawPaused(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = H / 768
        h.rect(x: 0, y: 24 * s, w: W, h: H - 68 * s, color: RGBA(0, 0, 0, 0.6))
        h.glowText("PAUSED", x: W / 2, y: H * 0.56, size: fontSize(56) * s, style: font(.display), color: color(1, 0.92, 0.8),
                   glowStrength: 0.5 * useCrispGlow, tracking: (isRetro ? 4 : 10) * s)
        switch controllerSession.pauseBanner {
        case .disconnected:
            h.text("CONTROLLER DISCONNECTED", x: W / 2, y: H * 0.49, size: 18 * s, style: .mono, align: .center, color: color(1.0, 0.38, 0.24))
            h.text("RECONNECT OR PRESS SPACE / F1 FOR KEYS", x: W / 2, y: H * 0.44, size: 14 * s, style: isRetro ? .mono : .body, align: .center, color: color(0.92, 0.96, 1))
        case .reconnected:
            h.text("CONTROLLER RECONNECTED", x: W / 2, y: H * 0.49, size: 18 * s, style: .mono, align: .center, color: color(0.45, 0.96, 0.44))
            h.text("F1, F2, ESC OR OPTIONS TO RESUME", x: W / 2, y: H * 0.44, size: 14 * s, style: isRetro ? .mono : .body, align: .center, color: color(0.92, 0.96, 1))
        case .none:
            h.text("F2 OR ESC TO CARRY ON", x: W / 2, y: H * 0.46, size: 15 * s, style: isRetro ? .mono : .body,
                   align: .center, color: color(0.84, 0.84, 0.92), tracking: 1.5 * s)
        }
        h.text("F11 TO END GAME (RETURN TO TITLE)", x: W / 2, y: H * 0.39, size: 14 * s, style: .mono, align: .center, color: gold)
        h.text("F8: \(controllerSession.statusText(showNoController: false))", x: W / 2, y: H * 0.34, size: 14 * s, style: .mono, align: .center, color: labelBlue)
    }

    // MARK: - Title page

    private func drawTitle(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = H / 768
        // The F5-F7 pages have a solid background of their own, so the attract mode doesn't show through.
        h.rect(x: 0, y: 24 * s, w: W, h: H - 68 * s, color: page == .none ? RGBA(0, 0, 0, 0.35) : color(0.016, 0.02, 0.035))
        drawScoreLine(into: &h, W: W, H: H)
        drawBottomBand(into: &h, W: W, H: H)
        switch page {
        case .scores: drawScoresPage(into: &h, W: W, H: H); return
        case .controls: drawControlsPage(into: &h, W: W, H: H); return
        case .scoring: drawScoringPage(into: &h, W: W, H: H); return
        case .none: break
        }

        let textStyle: FontStyle = isRetro ? .mono : .body
        let ly = H * 0.74
        let logoW = min(W * 0.84, 860 * s), logoH = logoW * 280 / 1200
        if isRetro {
            // Two lines of block letters: a burning warhead over the cool blue of the defences.
            let y = BBCTitle.yellow, r = BBCTitle.red, c = BBCTitle.cyan, wh = BBCTitle.white
            // On their own black, so the missiles don't show between the letters.
            TitlePanel.bbcTitle("MISSILE", into: &h, cx: W / 2, cy: ly + 52 * s, width: logoW, maxPixel: 12 * s, scale: s)
            TitlePanel.bbcTitle("COMMAND", into: &h, cx: W / 2, cy: ly - 52 * s, width: logoW, maxPixel: 12 * s, scale: s)
            BBCTitle.draw("MISSILE", into: &h, cx: W / 2, cy: ly + 52 * s, width: logoW, maxPixel: 12 * s, rows: [y, y, y, y, r, r, r, r])
            BBCTitle.draw("COMMAND", into: &h, cx: W / 2, cy: ly - 52 * s, width: logoW, maxPixel: 12 * s,
                          rows: [wh, wh, c, c, c, c, c, c])
        } else {
            h.sprite("dot", x: W / 2, y: ly, w: logoW * 1.25, h: logoH * 1.4, color: glow(color(0.24, 0.85, 1.0), 0.16))
            h.sprite("logo", x: W / 2, y: ly, w: logoW, h: logoH)
        }
        let tagY = isRetro ? ly - 136 * s : ly - logoH * 0.6
        // Each line of text on its own translucent black, so missiles and explosions don't run through it.
        let tag = "DEFEND THE CITIES.  HOLD THE SKY.", tagSize = (isRetro ? 16 : 17) * s, tagTracking = (isRetro ? 2 : 5) * s
        TitlePanel.line(into: &h, cx: W / 2, y: tagY, width: h.textWidth(tag, size: tagSize, style: textStyle, tracking: tagTracking), size: tagSize, scale: s, style: panel)
        h.text(tag, x: W / 2, y: tagY, size: tagSize, style: textStyle, align: .center, color: color(1, 0.88, 0.56), tracking: tagTracking)

        let blink: Float = Int(time * 2) % 2 == 0 ? 1 : 0.55
        let press = controllerSession.isMouseActive ? "PRESS SPACE, F1 OR CLICK TO PLAY" : "PRESS SPACE OR F1 TO PLAY"
        let pressStyle: FontStyle = isRetro ? .mono : .display
        let pressSize = (isRetro ? 23 : 25) * s, pressTracking = (isRetro ? 1 : 3) * s
        TitlePanel.line(into: &h, cx: W / 2, y: H * 0.49, width: h.textWidth(press, size: pressSize, style: pressStyle, tracking: pressTracking), size: pressSize, scale: s, style: panel)
        h.glowText(press, x: W / 2, y: H * 0.49, size: pressSize, style: pressStyle, color: gold * blink,
                   glowStrength: isRetro ? 0 : 0.3, tracking: pressTracking)
        let shown = min(engine.highScoreStore.entries.count, 3)
        if shown > 0 { TitlePanel.rows(into: &h, cx: W / 2, first: H * 0.41, last: H * 0.41 - Float(shown - 1) * 26 * s, width: 268 * s, scale: s, style: panel) }
        for (i, e) in engine.highScoreStore.entries.prefix(3).enumerated() {
            let y = H * 0.41 - Float(i) * 26 * s
            h.text("\(i + 1).", x: W / 2 - 110 * s, y: y, size: 18 * s, style: .mono, color: labelBlue)
            h.text(e.initials, x: W / 2 - 70 * s, y: y, size: 18 * s, style: .mono, color: ink)
            h.text("\(e.score)", x: W / 2 + 110 * s, y: y, size: 18 * s, style: .mono, align: .right, color: ink)
        }
        // Above the cities and silos along the bottom of the field.
        let hint = "F5 HIGH SCORES   ·   F6 CONTROLS   ·   F7 SCORING"
        TitlePanel.line(into: &h, cx: W / 2, y: H * 0.27, width: h.textWidth(hint, size: 14 * s, style: textStyle, tracking: 1 * s), size: 14 * s, scale: s, style: panel)
        h.text(hint, x: W / 2, y: H * 0.27, size: 14 * s, style: textStyle, align: .center,
               color: grey, tracking: 1 * s)
    }

    /// Behind title text: 70% black in Hi-Res; solid black in the BBC Micro picture, whose field is already
    /// black, so missiles and explosions stop cleanly at the panel's edge.
    private var panel: TitlePanel.Style { .standard(bbc: isRetro) }

    private func pageHeading(_ title: String, into h: inout SpriteBatch, W: Float, H: Float) {
        let s = H / 768
        h.glowText(title, x: W / 2, y: H * 0.80, size: 40 * s, style: .display, color: gold, glowStrength: isRetro ? 0 : 0.4,
                   tracking: 6 * s)
    }

    private func pageFooter(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = H / 768
        h.text("ESC TO CLOSE   ·   SPACE TO PLAY", x: W / 2, y: H * 0.07, size: 14 * s, style: .body, align: .center,
               color: grey, tracking: 1 * s)
    }

    /// F5: the whole high-score table.
    private func drawScoresPage(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = H / 768
        pageHeading("HIGH SCORES", into: &h, W: W, H: H)
        let top = H * 0.70
        h.text("NAME", x: W / 2 - 150 * s, y: top, size: 14 * s, style: .body, color: grey, tracking: 2 * s)
        h.text("SCORE", x: W / 2 + 70 * s, y: top, size: 14 * s, style: .body, align: .right, color: grey, tracking: 2 * s)
        h.text("WAVE", x: W / 2 + 190 * s, y: top, size: 14 * s, style: .body, align: .right, color: grey, tracking: 2 * s)
        for (i, e) in engine.highScoreStore.entries.prefix(HighScoreStore.maxEntries).enumerated() {
            let y = top - 44 * s - Float(i) * 40 * s
            h.text("\(i + 1).", x: W / 2 - 200 * s, y: y, size: 22 * s, style: .mono, color: labelBlue)
            h.text(e.initials, x: W / 2 - 150 * s, y: y, size: 22 * s, style: .mono, color: ink)
            h.text("\(e.score)", x: W / 2 + 70 * s, y: y, size: 22 * s, style: .mono, align: .right, color: ink)
            h.text("\(e.wave)", x: W / 2 + 190 * s, y: y, size: 22 * s, style: .mono, align: .right, color: grey)
        }
        pageFooter(into: &h, W: W, H: H)
    }

    /// F6: the keyboard, mouse and controller.
    private func drawControlsPage(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = H / 768
        pageHeading("CONTROLS", into: &h, W: W, H: H)
        let mouseFire = input.mouseFireMode == .smartNearest
            ? "Click: nearest battery   ·   Right click: Delta"
            : "Left: Alpha   ·   Middle: Delta   ·   Right: Omega"
        let groups: [(String, [(String, String)])] = [
            ("KEYBOARD", [("Aim", "← → ↑ ↓   (hold Shift to aim finely)"), ("Fire", "Space / Return: the nearest battery"),
                          ("Batteries", "A S D   ·   Z X C   ·   1 2 3   (Alpha, Delta, Omega)"), ("Pause", "F2  Esc  P")]),
            ("MOUSE / TRACKPAD", [("Aim", "The crosshair follows the pointer"), ("Fire", mouseFire),
                                  ("F9", "Mouse buttons: NEAREST or SILOS   ·   NOW: \(mouseFireWord)")]),
            ("CONTROLLER", [("Aim", "Either stick or the D-pad"), ("Fire", "A / ✕: the nearest battery"),
                            ("Batteries", "L1 L2 X / □: Alpha   ·   Y / △: Delta   ·   R1 R2 B / ○: Omega"),
                            ("Pause", "Menu / Options")]),
        ]
        var y = H * 0.71
        for (heading, rows) in groups {
            h.text(heading, x: W / 2, y: y, size: 16 * s, style: .display, align: .center, color: labelBlue, tracking: 3 * s)
            y -= 27 * s
            for r in rows {
                h.text(r.0.uppercased(), x: W / 2 - 150 * s, y: y, size: 14 * s, style: .body, align: .right, color: color(0.62, 0.72, 0.82),
                       tracking: 2 * s)
                h.text(r.1, x: W / 2 - 130 * s, y: y, size: 16 * s, style: .body, color: color(0.92, 0.96, 1))
                y -= 23 * s
            }
            y -= 14 * s
        }
        h.text("F8 CHOOSES KEYS, MOUSE OR JOYSTICK   ·   NOW: \(controllerSession.statusText(showNoController: true))", x: W / 2, y: H * 0.105, size: 15 * s, style: .body,
               align: .center, color: color(1, 0.85, 0.45), tracking: 1.5 * s)
        pageFooter(into: &h, W: W, H: H)
    }

    /// F7: what each threat is worth, and the bonuses.
    private func drawScoringPage(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = H / 768
        pageHeading("SCORING", into: &h, W: W, H: H)
        let rows: [(String, Float, Float, String, Int)] = [
            ("icbmHead", 22, 22, "ICBM", ScoringRules.icbmPoints),
            ("bomber", 46, 23, "Bomber", ScoringRules.flyerPoints),
            ("satellite", 32, 32, "Satellite", ScoringRules.flyerPoints),
            ("smartBomb", 26, 26, "Smart bomb", ScoringRules.smartBombPoints),
            ("abmStock", 9, 16, "Unused missile, end of wave", ScoringRules.unusedMissilePoints),
            ("cityIntact", 42, 28, "City saved, end of wave", ScoringRules.survivingCityPoints),
        ]
        for (i, r) in rows.enumerated() {
            let y = H * 0.70 - Float(i) * 50 * s
            let sprite = isRetro ? "retro_" + r.0 : r.0
            h.sprite(sprite, x: W / 2 - 210 * s, y: y + 7 * s, w: r.1 * s, h: r.2 * s,
                     color: r.0 == "cityIntact" ? palette.cityPrimary.tint : RGBA(1, 1, 1, 1))
            h.text(r.3, x: W / 2 - 170 * s, y: y, size: 20 * s, style: .body, color: color(0.90, 0.95, 1))
            h.text("\(r.4)", x: W / 2 + 220 * s, y: y, size: 20 * s, style: .mono, align: .right, color: gold)
        }
        let notes = [
            "Points are multiplied by the wave: x2 from wave 3, up to x6 from wave 11.",
            "A bonus city every \(ScoringRules.bonusCityInterval.formatted()) points rebuilds a lost city.",
            "Delta, the centre battery, fires the fastest missiles.",
        ]
        for (i, l) in notes.enumerated() {
            h.text(l, x: W / 2, y: H * 0.22 - Float(i) * 24 * s, size: 16 * s, style: .body, align: .center,
                   color: color(0.72, 0.82, 0.90))
        }
        pageFooter(into: &h, W: W, H: H)
    }

    private func drawInitials(into h: inout SpriteBatch, W: Float, H: Float) {
        guard case let .highScoreEntry(state) = engine.phase else { return }
        let s = H / 768
        let stDisp = font(.display), stMono = font(.mono), stBody = font(.body)
        h.rect(x: 0, y: 24 * s, w: W, h: H - 68 * s, color: RGBA(0, 0, 0, 0.55))
        drawScoreLine(into: &h, W: W, H: H)
        drawBottomBand(into: &h, W: W, H: H)
        h.glowText("NEW HIGH SCORE", x: W / 2, y: H * 0.68, size: fontSize(50) * s, style: stDisp, color: color(0.45, 0.95, 1.0),
                   glowStrength: 0.65 * useCrispGlow, tracking: isRetro ? 0 : 8 * s)
        h.text("\(state.score)", x: W / 2, y: H * 0.60, size: fontSize(34) * s, style: stMono, align: .center, color: color(1, 1, 1))
        let letters = Array(state.initialsString)
        for i in 0..<3 {
            let x = W / 2 + Float(i - 1) * 80 * s
            let sel = i == state.activeSlot
            let pulse: Float = sel ? 0.7 + 0.3 * sinf(Float(time) * 8) : 0.4
            h.rect(x: x - 30 * s, y: H * 0.42 - 14 * s, w: 60 * s, h: 4 * s, color: glow(color(0.45, 0.95, 1.0), 1.5 * pulse))
            h.glowText(String(letters[i]), x: x, y: H * 0.42, size: fontSize(64) * s, style: stDisp,
                       color: sel ? color(1, 1, 1) : color(0.75, 0.80, 0.88), glowStrength: 0.5 * useCrispGlow)
        }
        h.text("Type your initials, or use ↑ ↓ ← →.  Return to advance.", x: W / 2, y: H * 0.30, size: fontSize(18) * s, style: stBody,
               align: .center, color: color(0.82, 0.88, 0.94))
    }

    // MARK: - Screenshot / Debug Harness

    func debugPump(seconds: Double) {
        var t = 0.0
        while t < seconds {
            stepEngine(fixedStep)
            effects.update(dt: Float(fixedStep))
            time += fixedStep
            t += fixedStep
        }
        fade = 1
    }

    func debugSetView(_ size: CGSize, pixelHeight: CGFloat) {
        viewPoints = size
        self.pixelHeight = Float(pixelHeight)
    }

    func debugAdvanceTitle(_ seconds: Double) {
        var t = 0.0
        while t < seconds {
            update(dt: 1.0 / 60, viewPoints: viewPoints, pixelHeight: CGFloat(pixelHeight))
            t += 1.0 / 60
        }
    }

    func debugPause() { pauseIfPlaying() }
    func debugAbandon() { abandonGame() }
}
