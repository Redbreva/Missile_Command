import AppKit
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
    func glowTint(_ k: Float) -> RGBA { glow(color(r, g, b), k) }
}

/// Drives MissileCommandCore.GameEngine, effects, audio and HUD, and builds each rendered frame.
final class GameScene {
    enum Overlay { case none, paused }

    let atlas: Atlas
    let renderer: Renderer
    let audio: AudioEngine
    let input: InputManager
    let effects = Effects()
    let engine: GameEngine
    weak var host: GameSceneHost?

    var displayMode: RenderDisplayMode = .modern
    private var overlay: Overlay = .none
    private var time = 0.0
    private var accumulator = 0.0
    private let fixedStep = 1.0 / 120.0

    // 1024 x 768 playfield centered inside an 896-unit tall world with side command panels & top/bottom margins.
    private let viewWorldHeight: Float = 896
    private let cam = SIMD2<Float>(Float(Playfield.width / 2), Float(Playfield.height / 2))
    private var viewPoints = CGSize(width: 1440, height: 900)
    private var pixelHeight: Float = 1800

    private var menuIndex = 0
    private var menuRects: [CGRect] = []
    private var banner: Banner?
    private var fade: Float = 0
    private var gameOverTime = 0.0
    private var lastMouse: CGPoint?
    private var muted = false
    private var lastPhaseKey = ""

    init(renderer: Renderer, audio: AudioEngine, input: InputManager) {
        self.renderer = renderer
        self.atlas = renderer.atlas
        self.audio = audio
        self.input = input
        self.engine = GameEngine()
        renderer.setEmptyField()
        audio.startSong(Song.title, loop: true)
    }

    private var scale: Float {
        min(Float(viewPoints.height) / viewWorldHeight, Float(viewPoints.width) / 1380.0)
    }
    private var arenaRect: CGRect {
        let s = CGFloat(scale)
        let left = viewPoints.width / 2 - CGFloat(Playfield.width) / 2 * s
        let bottom = viewPoints.height / 2 - CGFloat(cam.y) * s
        return CGRect(x: left, y: bottom, width: CGFloat(Playfield.width) * s, height: CGFloat(Playfield.height) * s)
    }
    private var isRetro: Bool { displayMode == .micro || displayMode == .crt }
    private var useCrispGlow: Float { displayMode == .micro ? 0 : 1 }
    private func font(_ hd: FontStyle) -> FontStyle { isRetro ? .pixel : hd }
    private func fontSize(_ hdSize: Float) -> Float { isRetro ? hdSize * 0.62 : hdSize }
    private func fitText(_ h: inout SpriteBatch, _ text: String, x: Float, y: Float, size: Float, style: FontStyle,
                         align: TextAlign = .center, color c: RGBA, maxW: Float, tracking: Float = 0) {
        let w = h.textWidth(text, size: size, style: style, tracking: tracking)
        let k: Float = (w > maxW && w > 0.1) ? (maxW / w) : 1
        h.text(text, x: x, y: y, size: size * k, style: style, align: align, color: c, tracking: tracking * k)
    }

    /// Converts engine Y-down coordinate to Y-up renderer world coordinate.
    @inline(__always) private func w(_ p: Vec2) -> SIMD2<Float> {
        SIMD2(Float(p.x), Float(Playfield.height - p.y))
    }

    private func viewPointToLogical(_ p: CGPoint) -> Vec2? {
        let s = CGFloat(scale)
        guard s > 0.01 else { return nil }
        let x = Double(cam.x) + (Double(p.x) - Double(viewPoints.width) / 2) / Double(s)
        let yUp = Double(cam.y) + (Double(p.y) - Double(viewPoints.height) / 2) / Double(s)
        return Vec2(x, Playfield.height - yUp)
    }

    private var palette: ArcadePalette { engine.currentPalette }
    private var isTitle: Bool { if case .title = engine.phase { return true }; return false }
    private var isEntry: Bool { if case .highScoreEntry = engine.phase { return true }; return false }

    // MARK: - Commands

    func startGame() {
        engine.startNewGame()
        effects.reset()
        fade = 0
        overlay = .none
        audio.startSong(nil, loop: false)
        audio.flyerOn = false
        audio.smartBombOn = false
        banner = Banner(title: "WAVE \(engine.wave)",
                        subtitle: "\(engine.currentMultiplier)× SCORE  ·  \(palette.name.uppercased())",
                        time: 0, duration: 2.0, tint: palette.hudAccent.tint)
        menuIndex = 0
        lastPhaseKey = ""
    }

    private func returnToTitle() {
        engine.returnToTitle()
        overlay = .none
        effects.reset()
        audio.flyerOn = false
        audio.smartBombOn = false
        audio.startSong(Song.title, loop: true)
        menuIndex = 0
        fade = 0
    }

    func pauseIfPlaying() {
        if !isTitle && !isEntry, overlay == .none, !engine.isPaused {
            engine.togglePause()
            overlay = .paused
            menuIndex = 0
            audio.flyerOn = false
            audio.smartBombOn = false
            input.clearAll()
        }
    }

    func toggleMute() {
        muted.toggle()
        audio.masterMuted = muted
    }

    func cycleDisplayMode() {
        displayMode = RenderDisplayMode(rawValue: (displayMode.rawValue + 1) % RenderDisplayMode.allCases.count) ?? .modern
        banner = Banner(title: displayMode.title, subtitle: "DISPLAY MODE", time: 0, duration: 1.5, tint: color(0.45, 0.92, 1))
    }

    func toggleMouseFireMode() {
        input.mouseFireMode = (input.mouseFireMode == .smartNearest) ? .threeButtonSilos : .smartNearest
        banner = Banner(title: "MOUSE MODE", subtitle: input.mouseFireMode.title.uppercased(), time: 0, duration: 1.7, tint: color(1, 0.85, 0.35))
    }

    // MARK: - Update

    func update(dt rawDt: Double, viewPoints: CGSize, pixelHeight: CGFloat) {
        let dt = min(rawDt, 0.1)
        self.viewPoints = viewPoints
        self.pixelHeight = Float(pixelHeight)
        time += dt
        fade = min(1, fade + Float(dt) * 1.8)

        if input.wasPressed(InputManager.K.m) && !isEntry { toggleMute() }
        if input.wasPressed(InputManager.K.g) && !isEntry { cycleDisplayMode() }
        if input.wasPressed(InputManager.K.f) && !isEntry { host?.toggleFullscreen() }

        if overlay == .paused {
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
        input.updateLightBar(palette: palette, cityHitFlash: engine.cityHitFlash, active: !isTitle && overlay == .none)
        input.endFrame()
    }

    private func hoverMenu() {
        if let m = input.mousePoint, m != lastMouse {
            lastMouse = m
            if let i = menuRects.firstIndex(where: { $0.contains(m) }), i != menuIndex {
                menuIndex = i
                audio.menuMove()
            }
        }
    }

    private func titleItems() -> [String] {
        let mMode = input.mouseFireMode == .smartNearest ? "SMART + DELTA" : "3-BUTTON SILOS"
        return ["PLAY", "DISPLAY  \(displayMode.title)", "MOUSE  \(mMode)", "SOUND  \(muted ? "OFF" : "ON")", "QUIT"]
    }

    private func pauseItems() -> [String] {
        let mMode = input.mouseFireMode == .smartNearest ? "SMART + DELTA" : "3-BUTTON SILOS"
        return ["RESUME", "DISPLAY  \(displayMode.title)", "MOUSE  \(mMode)", "SOUND  \(muted ? "OFF" : "ON")", "ABANDON GAME"]
    }

    private func updateTitle(_ dt: Double) {
        stepEngine(dt)
        hoverMenu()
        let m = input.menu()
        let items = titleItems()
        if m.up { menuIndex = (menuIndex + items.count - 1) % items.count; audio.menuMove() }
        if m.down { menuIndex = (menuIndex + 1) % items.count; audio.menuMove() }
        if m.confirm {
            if input.lastDevice == .mouse, let mp = input.mousePoint, !menuRects.isEmpty,
               !menuRects.contains(where: { $0.contains(mp) }) {
                audio.menuSelect()
                startGame()
                return
            }
            audio.menuSelect()
            switch menuIndex {
            case 0: startGame()
            case 1: cycleDisplayMode()
            case 2: toggleMouseFireMode()
            case 3: toggleMute()
            default: host?.quitApp()
            }
        }
    }

    private func updatePaused() {
        audio.flyerOn = false
        audio.smartBombOn = false
        hoverMenu()
        let m = input.menu()
        let items = pauseItems()
        if m.pause || m.back || input.consumeControllerPauseEdge() {
            engine.togglePause()
            overlay = .none
            return
        }
        if m.up { menuIndex = (menuIndex + items.count - 1) % items.count; audio.menuMove() }
        if m.down { menuIndex = (menuIndex + 1) % items.count; audio.menuMove() }
        if m.confirm {
            audio.menuSelect()
            switch menuIndex {
            case 0: engine.togglePause(); overlay = .none
            case 1: cycleDisplayMode()
            case 2: toggleMouseFireMode()
            case 3: toggleMute()
            default:
                engine.togglePause()
                returnToTitle()
            }
        }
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
        let sc = max(0.01, scale)
        let W = Float(viewPoints.width), H = Float(viewPoints.height)
        let viewW = W / sc, viewH = H / sc
        var shakeOff = SIMD2<Float>(0, 0)
        let shake = max(effects.shake, Float(engine.screenShake) * 0.55)
        if shake > 0 { shakeOff = SIMD2(effects.r(-1, 1), effects.r(-1, 1)) * shake * 0.55 }
        let c = cam + shakeOff
        frame.worldXform = SIMD4(c.x, c.y, 2 / viewW, 2 / viewH)
        frame.hudXform = SIMD4(W / 2, H / 2, 2 / W, 2 / H)
        frame.isRetro = isRetro
        let a = arenaRect
        frame.arenaClipUV = SIMD4(
            Float(a.minX / max(1, viewPoints.width)),
            Float((viewPoints.height - a.maxY) / max(1, viewPoints.height)),
            Float(a.maxX / max(1, viewPoints.width)),
            Float((viewPoints.height - a.minY) / max(1, viewPoints.height))
        )
        frame.terrain = backdropUniforms(cam: c, viewW: viewW, viewH: viewH)

        var world = SpriteBatch(atlas: atlas)
        var hud = SpriteBatch(atlas: atlas)
        drawField(into: &world)
        effects.draw(into: &world, isRetro: isRetro)

        if isTitle {
            drawTitle(into: &hud, W: W, H: H)
        } else if isEntry {
            drawHUD(into: &hud, W: W, H: H)
            drawInitials(into: &hud, W: W, H: H)
        } else {
            drawHUD(into: &hud, W: W, H: H)
            drawCenterPhaseOverlays(into: &hud, W: W, H: H)
            if overlay == .paused { drawMenuPanel(title: "PAUSED", items: pauseItems(), into: &hud, W: W, H: H) }
        }
        frame.world = world.items
        frame.hud = hud.items
        let bloomAmt: Float = displayMode == .modern ? 0.42 : (displayMode == .crt ? 0.20 : 0.0)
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

    private func drawHUD(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = max(0.55, min(1.5, min(H / 900, W / 1380)))
        let a = arenaRect
        let sideW = Float(a.minX)
        let ss = min(s, max(0.42, (sideW - 16) / 184.0))
        let maxSideW = max(60, sideW - 18)
        let leftX = sideW / 2, rightX = (Float(a.maxX) + W) / 2
        let pal = palette
        let label = color(0.78, 0.84, 0.92)
        let bright = color(0.98, 0.98, 0.96)
        let stBody = font(.body), stMono = font(.mono), stDisp = font(.display)

        fitText(&h, "SCORE", x: leftX, y: H - 76 * ss, size: fontSize(15) * ss, style: stBody, color: label, maxW: maxSideW, tracking: isRetro ? 0 : 2.5 * ss)
        h.glowText(String(format: "%06d", engine.score), x: leftX, y: H - 112 * ss, size: fontSize(30) * ss, style: stMono, color: bright, glowStrength: 0.35 * useCrispGlow)
        fitText(&h, "HIGH SCORE", x: leftX, y: H - 170 * ss, size: fontSize(15) * ss, style: stBody, color: pal.hudPrimary.tint, maxW: maxSideW, tracking: isRetro ? 0 : 2.5 * ss)
        h.glowText(String(format: "%06d", engine.highScore), x: leftX, y: H - 204 * ss, size: fontSize(24) * ss, style: stMono, color: bright * 0.88, glowStrength: 0.2 * useCrispGlow)

        fitText(&h, "MULTIPLIER", x: leftX, y: H - 268 * ss, size: fontSize(14) * ss, style: stBody, color: label, maxW: maxSideW, tracking: isRetro ? 0 : 2.5 * ss)
        h.glowText("×\(engine.currentMultiplier)", x: leftX, y: H - 314 * ss, size: fontSize(42) * ss, style: stDisp, color: pal.hudAccent.tint, glowStrength: 0.55 * useCrispGlow)

        fitText(&h, "BONUS CITY", x: leftX, y: H - 380 * ss, size: fontSize(14) * ss, style: stBody, color: label, maxW: maxSideW, tracking: isRetro ? 0 : 2 * ss)
        fitText(&h, "\(ScoringRules.bonusCityInterval) PTS", x: leftX, y: H - 404 * ss, size: fontSize(15) * ss, style: stMono, color: color(0.72, 0.95, 0.80), maxW: maxSideW)
        if engine.bonusCitiesBanked > 0 {
            h.glowText("BANKED +\(engine.bonusCitiesBanked)", x: leftX, y: H - 432 * ss, size: fontSize(14) * ss, style: stDisp,
                       color: color(0.45, 1.0, 0.65), glowStrength: 0.45 * useCrispGlow)
        }

        // Right panel: Wave, Cities & Battery Reserve Summary
        fitText(&h, "WAVE", x: rightX, y: H - 76 * ss, size: fontSize(15) * ss, style: stBody, color: label, maxW: maxSideW, tracking: isRetro ? 0 : 2.5 * ss)
        h.glowText("\(engine.wave)", x: rightX, y: H - 118 * ss, size: fontSize(40) * ss, style: stDisp, color: pal.hudAccent.tint, glowStrength: 0.55 * useCrispGlow)
        fitText(&h, pal.name.uppercased(), x: rightX, y: H - 146 * ss, size: fontSize(13) * ss, style: stBody, color: pal.groundHighlight.tint, maxW: maxSideW, tracking: isRetro ? 0 : 1.5 * ss)

        fitText(&h, "CITIES", x: rightX, y: H - 204 * ss, size: fontSize(14) * ss, style: stBody, color: label, maxW: maxSideW, tracking: isRetro ? 0 : 2.5 * ss)
        let cityIntactSpr = isRetro ? "retro_cityIntact" : "cityIntact"
        let cityRuinSpr = isRetro ? "retro_cityRuined" : "cityRuined"
        for i in 0..<6 {
            let row = i / 3, col = i % 3
            let cx = rightX + (Float(col) - 1.0) * 44 * ss
            let cy = H - 234 * ss - Float(row) * 28 * ss
            let alive = engine.cities[i].alive
            h.sprite(alive ? cityIntactSpr : cityRuinSpr, x: cx, y: cy, w: 30 * ss, h: 20 * ss,
                     color: alive ? pal.cityPrimary.tint : color(0.45, 0.3, 0.3, 0.6))
        }

        fitText(&h, "BATTERIES", x: rightX, y: H - 322 * ss, size: fontSize(14) * ss, style: stBody, color: label, maxW: maxSideW, tracking: isRetro ? 0 : 2 * ss)
        for silo in engine.silos {
            let y = H - 350 * ss - Float(silo.slot.rawValue) * 24 * ss
            let statusCol = !silo.alive ? color(0.85, 0.25, 0.25) : (silo.isLowAmmo ? color(1, 0.85, 0.25) : color(0.45, 0.96, 1.0))
            let val = silo.alive ? String(format: "%02d", silo.ammo) : "OUT"
            h.text(silo.slot.label, x: rightX - 54 * ss, y: y, size: fontSize(14) * ss, style: stMono, color: label)
            h.text(val, x: rightX + 54 * ss, y: y, size: fontSize(15) * ss, style: stMono, align: .right, color: statusCol)
        }

        drawControls(into: &h, x: rightX, y: 205 * ss, s: ss, maxW: maxSideW)
        h.text("M mute   G \(displayMode.title.lowercased())   Esc pause", x: W / 2, y: 12 * s, size: fontSize(13) * s, style: stBody,
               align: .center, color: color(0.60, 0.66, 0.74), tracking: isRetro ? 0 : 1 * s)

        if let bn = banner { drawBanner(bn, into: &h, W: W, H: H, s: s) }
    }

    private func drawCenterPhaseOverlays(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = max(0.55, min(1.5, min(H / 900, W / 1380)))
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

    // MARK: - Title & Menus

    private func drawMenuPanel(title: String, items: [String], into h: inout SpriteBatch, W: Float, H: Float) {
        let s = max(0.55, min(1.5, min(H / 900, W / 1380)))
        h.rect(x: 0, y: 0, w: W, h: H, color: RGBA(0, 0, 0, 0.65))
        h.glowText(title, x: W / 2, y: H * 0.65, size: fontSize(54) * s, style: font(.display), color: color(0.45, 0.95, 1.0), glowStrength: 0.55 * useCrispGlow, tracking: isRetro ? 0 : 10 * s)
        drawMenuItems(items, into: &h, W: W, topY: H * 0.52, s: s)
    }

    private func drawMenuItems(_ items: [String], into h: inout SpriteBatch, W: Float, topY: Float, s: Float) {
        menuRects = []
        let stDisp = font(.display)
        let itemSize = fontSize(22) * s
        let track: Float = isRetro ? 0 : 2.5 * s
        for (i, item) in items.enumerated() {
            let y = topY - Float(i) * 42 * s
            let sel = i == menuIndex
            let tw = h.textWidth(item, size: itemSize, style: stDisp, tracking: track)
            menuRects.append(CGRect(x: CGFloat(W / 2 - tw / 2 - 30 * s), y: CGFloat(y - 12 * s),
                                    width: CGFloat(tw + 60 * s), height: CGFloat(36 * s)))
            if sel {
                if !isRetro {
                    let pulse = 0.75 + 0.25 * sinf(Float(time) * 6)
                    h.segment("vignetteBar", from: SIMD2(W / 2 - tw / 2 - 60 * s, y + 9 * s), to: SIMD2(W / 2 + tw / 2 + 60 * s, y + 9 * s),
                              thickness: 30 * s, color: glow(color(0.24, 0.80, 1.0), 0.42 * pulse))
                }
                h.text("›", x: W / 2 - tw / 2 - 24 * s, y: y, size: itemSize, style: stDisp, align: .center, color: color(0.45, 0.96, 1.0))
            }
            h.text(item, x: W / 2, y: y, size: itemSize, style: stDisp, align: .center,
                   color: sel ? color(1, 1, 1) : color(0.65, 0.70, 0.78), tracking: track)
        }
    }

    private func drawTitle(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = max(0.55, min(1.5, min(H / 900, W / 1380)))
        let a = arenaRect
        let sideW = Float(a.minX)
        let ss = min(s, max(0.42, (sideW - 16) / 184.0))
        let maxSideW = max(60, sideW - 18)
        h.rect(x: Float(a.minX), y: Float(a.minY), w: Float(a.width), h: Float(a.height), color: RGBA(0, 0, 0, isRetro ? 0.50 : 0.42))

        let logoW: Float
        let logoH: Float
        let ly = H * 0.78
        if isRetro {
            logoW = min(Float(a.width) * 0.86, 760 * s)
            logoH = logoW * 120 / 640
            h.sprite("retro_logo", x: W / 2, y: ly, w: logoW, h: logoH)
        } else {
            logoW = min(Float(a.width) * 0.90, 920 * s)
            logoH = logoW * 280 / 1200
            h.sprite("dot", x: W / 2, y: ly, w: logoW * 1.25, h: logoH * 1.4, color: glow(color(0.24, 0.85, 1.0), 0.16))
            h.sprite("logo", x: W / 2, y: ly, w: logoW, h: logoH)
        }
        h.text("DEFEND THE CITIES.  HOLD THE SKY.", x: W / 2 + 1.5, y: ly - logoH * 0.56 - 1.5, size: fontSize(15) * s, style: font(.body), align: .center,
               color: RGBA(0, 0, 0, 0.85), tracking: isRetro ? 0 : 5 * s)
        h.text("DEFEND THE CITIES.  HOLD THE SKY.", x: W / 2, y: ly - logoH * 0.56, size: fontSize(15) * s, style: font(.body), align: .center,
               color: color(1, 0.88, 0.56), tracking: isRetro ? 0 : 5 * s)
        drawMenuItems(titleItems(), into: &h, W: W, topY: H * 0.52, s: s)

        // Left command panel: Threats & Scoring Legend
        let leftX = sideW / 2, rightX = (Float(a.maxX) + W) / 2
        let stDisp = font(.display), stBody = font(.body), stMono = font(.mono)
        fitText(&h, "THREATS & POINTS", x: leftX, y: H * 0.74, size: fontSize(15) * ss, style: stDisp, color: color(0.45, 0.95, 1.0), maxW: maxSideW, tracking: isRetro ? 0 : 3 * ss)
        let rows: [(String, Float, String)] = isRetro ? [
            ("retro_icbmHead", 18, "ICBM   \(ScoringRules.icbmPoints)"),
            ("retro_bomber", 32, "Bomber   \(ScoringRules.flyerPoints)"),
            ("retro_satellite", 24, "Satellite   \(ScoringRules.flyerPoints)"),
            ("retro_smartBomb", 22, "Smart Bomb   \(ScoringRules.smartBombPoints)"),
            ("retro_cityIntact", 32, "City Saved   \(ScoringRules.survivingCityPoints)")
        ] : [
            ("icbmHead", 22, "ICBM   \(ScoringRules.icbmPoints)"),
            ("bomber", 34, "Bomber   \(ScoringRules.flyerPoints)"),
            ("satellite", 28, "Satellite   \(ScoringRules.flyerPoints)"),
            ("smartBomb", 24, "Smart Bomb   \(ScoringRules.smartBombPoints)"),
            ("cityIntact", 32, "City Saved   \(ScoringRules.survivingCityPoints)")
        ]
        for (i, r) in rows.enumerated() {
            let y = H * 0.74 - 50 * ss - Float(i) * 48 * ss
            let hScale: Float = (r.0 == "bomber" || r.0 == "retro_bomber") ? 0.55 : 1.0
            h.sprite(r.0, x: leftX - 66 * ss, y: y + 6 * ss, w: r.1 * ss, h: r.1 * ss * hScale)
            fitText(&h, r.2, x: leftX - 42 * ss, y: y, size: fontSize(13.5) * ss, style: stBody, align: .left,
                    color: color(0.92, 0.95, 0.98), maxW: max(40, sideW - 56 * ss))
        }
        fitText(&h, "Delta (Center) is fastest.", x: leftX, y: H * 0.74 - 314 * ss, size: fontSize(12) * ss, style: stBody,
                color: color(0.76, 0.82, 0.90), maxW: maxSideW)
        fitText(&h, "Bonus City every 10,000 pts.", x: leftX, y: H * 0.74 - 334 * ss, size: fontSize(12) * ss, style: stBody,
                color: color(0.55, 0.95, 0.72), maxW: maxSideW)

        if Int(time / 8) % 2 == 1 {
            fitText(&h, "HIGH SCORES", x: rightX, y: H * 0.74, size: fontSize(15) * ss, style: stDisp,
                    color: color(1, 0.82, 0.35), maxW: maxSideW, tracking: isRetro ? 0 : 3 * ss)
            for (i, e) in engine.highScoreStore.entries.prefix(8).enumerated() {
                let y = H * 0.74 - 36 * ss - Float(i) * 26 * ss
                h.text("\(i + 1). \(e.initials)", x: rightX - 72 * ss, y: y, size: fontSize(14.5) * ss, style: stMono, color: color(0.88, 0.92, 0.96))
                h.text("\(e.score)", x: rightX + 72 * ss, y: y, size: fontSize(14.5) * ss, style: stMono, align: .right, color: color(0.45, 0.95, 1.0))
            }
        } else {
            drawControls(into: &h, x: rightX, y: H * 0.74, s: ss, maxW: maxSideW)
        }
        h.text("M mute   G display   F full screen   Esc pause", x: W / 2, y: 12 * s, size: fontSize(12.5) * s, style: stBody,
               align: .center, color: color(0.60, 0.66, 0.74), tracking: isRetro ? 0 : 1 * s)
    }

    private func drawControls(into h: inout SpriteBatch, x: Float, y: Float, s: Float, maxW: Float) {
        let rows: [(String, String)]
        let heading: String
        switch input.lastDevice {
        case .playstation:
            heading = "DUALSENSE"
            rows = [("Aim", "Stick / D-pad"), ("Batteries", "□ / △ / ○"), ("Nearest", "✕   Pause: Options")]
        case .xbox:
            heading = "XBOX"
            rows = [("Aim", "Stick / D-pad"), ("Batteries", "X / Y / B"), ("Nearest", "A   Pause: Menu")]
        case .gamepad:
            heading = "CONTROLLER"
            rows = [("Aim", "Stick / D-pad"), ("Batteries", "X / Y / B"), ("Nearest", "A   Pause: Menu")]
        case .mouse:
            heading = "MOUSE / TRACKPAD"
            let fireDesc = input.mouseFireMode == .smartNearest ? "L Near  R Delta" : "L Alpha  R Omega"
            rows = [("Aim", "Cursor 1:1"), ("Fire", fireDesc), ("Pause", "Esc / P")]
        case .keyboard:
            heading = "KEYBOARD"
            rows = [("Aim", "Arrows (+Shift fine)"), ("Batteries", "A / S / D  (1 / 2 / 3)"), ("Nearest", "Space   Pause: Esc")]
        }
        let stDisp = font(.display), stBody = font(.body)
        fitText(&h, heading, x: x, y: y, size: fontSize(15) * s, style: stDisp, color: color(0.45, 0.92, 1.0), maxW: maxW, tracking: isRetro ? 0 : 3 * s)
        for (i, r) in rows.enumerated() {
            let yy = y - 34 * s - Float(i) * 44 * s
            fitText(&h, r.0.uppercased(), x: x, y: yy, size: fontSize(13) * s, style: stBody, color: color(0.74, 0.80, 0.88), maxW: maxW, tracking: isRetro ? 0 : 2 * s)
            fitText(&h, r.1, x: x, y: yy - 18 * s, size: fontSize(14) * s, style: stBody, color: color(0.95, 0.97, 1.0), maxW: maxW)
        }
    }

    private func drawInitials(into h: inout SpriteBatch, W: Float, H: Float) {
        guard case let .highScoreEntry(state) = engine.phase else { return }
        let s = max(0.55, min(1.5, min(H / 900, W / 1380)))
        let stDisp = font(.display), stMono = font(.mono), stBody = font(.body)
        h.rect(x: 0, y: 0, w: W, h: H, color: RGBA(0, 0, 0, 0.55))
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
}
