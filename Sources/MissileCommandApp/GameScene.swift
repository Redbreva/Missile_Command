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

    private var scale: Float { Float(viewPoints.height) / viewWorldHeight }
    private var arenaRect: CGRect {
        let s = CGFloat(scale)
        let left = viewPoints.width / 2 - CGFloat(Playfield.width) / 2 * s
        let bottom = viewPoints.height / 2 - CGFloat(cam.y) * s
        return CGRect(x: left, y: bottom, width: CGFloat(Playfield.width) * s, height: CGFloat(Playfield.height) * s)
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

        for c in engine.cities where !c.alive && !isTitle {
            effects.smokePlume(at: w(c.position) + SIMD2(0, 8), dt: Float(dt))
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
        let aspect = Float(viewPoints.width / max(1, viewPoints.height))
        let viewH = viewWorldHeight, viewW = viewH * aspect
        var shakeOff = SIMD2<Float>(0, 0)
        let shake = max(effects.shake, Float(engine.screenShake) * 0.55)
        if shake > 0 { shakeOff = SIMD2(effects.r(-1, 1), effects.r(-1, 1)) * shake * 0.55 }
        let c = cam + shakeOff
        frame.worldXform = SIMD4(c.x, c.y, 2 / viewW, 2 / viewH)
        let W = Float(viewPoints.width), H = Float(viewPoints.height)
        frame.hudXform = SIMD4(W / 2, H / 2, 2 / W, 2 / H)
        frame.terrain = backdropUniforms(cam: c, viewW: viewW, viewH: viewH)

        var world = SpriteBatch(atlas: atlas)
        var hud = SpriteBatch(atlas: atlas)
        drawField(into: &world)
        effects.draw(into: &world)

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
        if input.lastDevice == .mouse, let m = input.mousePoint, isTitle || overlay == .paused {
            hud.sprite("reticle", x: Float(m.x), y: Float(m.y), w: 22, h: 22, color: glow(color(0.45, 0.96, 1.0), 0.9))
        }
        frame.world = world.items
        frame.hud = hud.items
        frame.composite.a = SIMD4(Float(displayMode.rawValue), displayMode == .crt ? 0.78 : 0.48, Float(time), fade)
        frame.composite.flash = effects.screenFlash
    }

    private func backdropUniforms(cam c: SIMD2<Float>, viewW: Float, viewH: Float) -> TerrainUniforms {
        let pal = palette
        var u = TerrainUniforms()
        u.cam = SIMD4(c.x, c.y, viewW, viewH)
        u.params = SIMD4(Float(time), 0, viewH / max(1, pixelHeight), Float(engine.wave) * 1.4)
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

        // 1. Defended Cities (6 slots along valley floor y_up = 104)
        let cityCol = lerp(pal.cityPrimary.tint, color(1, 1, 1), 0.25)
        let winCol = pal.cityAccent.tint
        for city in engine.cities {
            let p = w(city.position)
            if city.alive {
                b.sprite("dot", x: p.x, y: p.y + 18, w: 72, h: 48, color: glow(winCol, 0.22))
                b.sprite("cityIntact", x: p.x, y: p.y + 21, w: 66, h: 44, color: cityCol)
                b.sprite("cityWindowGlow", x: p.x, y: p.y + 21, w: 66, h: 44, color: glow(winCol, 1.15))
            } else {
                b.sprite("cityRuined", x: p.x, y: p.y + 18, w: 66, h: 38)
                b.sprite("cityRuinGlow", x: p.x, y: p.y + 18, w: 66, h: 38, color: glow(color(1, 0.4, 0.1), 0.75 + 0.25 * sinf(t * 7 + Float(city.index))))
            }
        }

        // 2. Silo Command Bunkers & 1-2-3-4 Missile Pyramids
        for silo in engine.silos {
            let p = w(silo.position) // y_up = 128 at launch mouth
            if silo.alive {
                b.sprite("siloIntact", x: p.x, y: p.y + 5, w: 60, h: 34)
                // Classic 1-2-3-4 pyramid of ABM missiles tucked cleanly on mound face below launch deck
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
                    b.text("OUT", x: p.x, y: p.y - 68, size: 12, style: .display, align: .center, color: color(1, 0.25, 0.25))
                } else if silo.isLowAmmo && Int(silo.lowFlashTimer * 6) % 2 == 0 {
                    b.text("LOW", x: p.x, y: p.y - 68, size: 12, style: .display, align: .center, color: color(1, 0.85, 0.2))
                }
            } else {
                b.sprite("siloRuined", x: p.x, y: p.y + 4, w: 62, h: 34)
                b.text("DESTROYED", x: p.x, y: p.y - 40, size: 10, style: .display, align: .center, color: color(0.95, 0.3, 0.25))
            }
        }

        // 3. Enemy ICBM Reentry Contrails & Warheads
        let enemyTrailCol = pal.enemyTrail.tint
        for icbm in engine.enemyMissiles {
            let o = w(icbm.origin), p = w(icbm.pos)
            b.segment("bolt", from: o, to: p, thickness: 5.5, color: glow(enemyTrailCol, 0.55))
            b.segment("white", from: o, to: p, thickness: 1.8, color: enemyTrailCol)
            let ang = atan2f(Float(-icbm.velocity.y), Float(icbm.velocity.x))
            b.sprite("icbmHead", x: p.x, y: p.y, w: 16, h: 16, rotation: ang)
        }

        // 4. Smart Bombs & Evading Trails
        for sb in engine.smartBombs {
            let pts = sb.trailHistory.map(w)
            for i in 1..<pts.count {
                let a = Float(i) / Float(max(1, pts.count))
                b.segment("bolt", from: pts[i - 1], to: pts[i], thickness: 3.5, color: glow(color(1, 0.35, 0.92), 0.7 * a))
            }
            let p = w(sb.pos)
            b.sprite("smartBombGlow", x: p.x, y: p.y, w: 34, h: 34, color: glow(color(1, 0.38, 0.96), 1.15))
            b.sprite("smartBomb", x: p.x, y: p.y, w: 22, h: 22, rotation: Float(sb.spinAngle))
        }

        // 5. Strategic Bombers & Killer Satellites
        for flyer in engine.flyers {
            let p = w(flyer.pos)
            let flip: Float = flyer.vx < 0 ? -1 : 1
            if flyer.kind == .bomber {
                b.sprite("bomberGlow", x: p.x, y: p.y, w: 62 * flip, h: 30, color: glow(color(1, 0.45, 0.15), 1.1))
                b.sprite("bomber", x: p.x, y: p.y, w: 54 * flip, h: 25)
            } else {
                b.sprite("satelliteGlow", x: p.x, y: p.y, w: 46, h: 46, rotation: Float(flyer.animPhase * 0.5),
                         color: glow(color(1, 0.3, 0.25), 1.15))
                b.sprite("satellite", x: p.x, y: p.y, w: 36, h: 36, rotation: Float(flyer.animPhase * 0.5))
            }
        }

        // 6. Player ABM Interceptors & Target Lock Markers
        let playerTrailCol = pal.playerTrail.tint
        for pm in engine.playerMissiles {
            let o = w(pm.origin), p = w(pm.pos), tgt = w(pm.target)
            b.sprite("targetMark", x: tgt.x, y: tgt.y, w: 13, h: 13, rotation: t * 2.5, color: glow(playerTrailCol, 1.3))
            b.segment("bolt", from: o, to: p, thickness: 5.5, color: glow(playerTrailCol, 0.65))
            b.segment("white", from: o, to: p, thickness: 2.0, color: playerTrailCol)
            let ang = atan2f(Float(-pm.velocity.y), Float(pm.velocity.x))
            b.sprite("abmHead", x: p.x, y: p.y, w: 16, h: 16, rotation: ang)
        }

        // 7. Volumetric Plasma Fireball Explosions (NO plain flat circles!)
        let cycle = pal.explosionCycle
        for exp in engine.explosions {
            let p = w(exp.pos)
            let d = Float(exp.radius) * 2.15
            guard d > 2 else { continue }
            let idx0 = Int(exp.age * 16) % max(1, cycle.count)
            let idx1 = (idx0 + 2) % max(1, cycle.count)
            let outerCol = cycle[idx0].tint
            let innerCol = cycle[idx1].tint
            let k = Float(sin(exp.normalizedLife * .pi))

            b.sprite("dot", x: p.x, y: p.y, w: d * 1.9, h: d * 1.9, color: glow(outerCol, 0.38 * k))
            b.sprite("fireballCore", x: p.x, y: p.y, w: d * 1.18, h: d * 1.18, rotation: Float(exp.age * 1.4), color: glow(outerCol, 1.35))
            b.sprite("fireballCore", x: p.x, y: p.y, w: d * 0.78, h: d * 0.78, rotation: Float(-exp.age * 2.1), color: glow(innerCol, 1.65))
            b.sprite("dot", x: p.x, y: p.y, w: d * 0.42, h: d * 0.42, color: glow(color(1, 0.98, 0.90), 1.45 * k))
            if exp.normalizedLife < 0.35 {
                let fk = 1.0 - Float(exp.normalizedLife / 0.35)
                b.sprite("ring", x: p.x, y: p.y, w: d * (0.95 + 0.3 * (1 - fk)), h: d * (0.95 + 0.3 * (1 - fk)),
                         color: glow(color(1, 0.96, 0.85), 0.38 * fk))
                b.sprite("flare", x: p.x, y: p.y, w: d * 1.35, h: d * 1.35, rotation: Float(exp.age), color: glow(color(1, 1, 0.95), 1.35 * fk))
            }
        }

        // 8. Precision Crosshair
        if !isTitle, case .playing = engine.phase {
            let cp = w(engine.crosshair)
            b.sprite("dot", x: cp.x, y: cp.y, w: 32, h: 32, color: glow(pal.crosshair.tint, 0.35))
            b.sprite("crosshair", x: cp.x, y: cp.y, w: 26, h: 26, color: pal.crosshair.tint)
        }
    }

    // MARK: - HUD & Overlays

    private func drawHUD(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = max(0.60, min(1.5, H / 900))
        let a = arenaRect
        let leftX = Float(a.minX) / 2, rightX = (Float(a.maxX) + W) / 2
        let pal = palette
        let label = color(0.78, 0.84, 0.92)
        let bright = color(0.98, 0.98, 0.96)

        h.text("SCORE", x: leftX, y: H - 76 * s, size: 15 * s, style: .body, align: .center, color: label, tracking: 2.5 * s)
        h.glowText(String(format: "%06d", engine.score), x: leftX, y: H - 112 * s, size: 30 * s, style: .mono, color: bright, glowStrength: 0.35)
        h.text("HIGH SCORE", x: leftX, y: H - 170 * s, size: 15 * s, style: .body, align: .center, color: pal.hudPrimary.tint, tracking: 2.5 * s)
        h.glowText(String(format: "%06d", engine.highScore), x: leftX, y: H - 204 * s, size: 24 * s, style: .mono, color: bright * 0.88, glowStrength: 0.2)

        h.text("MULTIPLIER", x: leftX, y: H - 268 * s, size: 14 * s, style: .body, align: .center, color: label, tracking: 2.5 * s)
        h.glowText("×\(engine.currentMultiplier)", x: leftX, y: H - 314 * s, size: 42 * s, style: .display, color: pal.hudAccent.tint, glowStrength: 0.55)

        h.text("BONUS CITY", x: leftX, y: H - 380 * s, size: 14 * s, style: .body, align: .center, color: label, tracking: 2 * s)
        h.text("\(ScoringRules.bonusCityInterval) PTS", x: leftX, y: H - 404 * s, size: 15 * s, style: .mono, align: .center, color: color(0.72, 0.95, 0.80))
        if engine.bonusCitiesBanked > 0 {
            h.glowText("BANKED +\(engine.bonusCitiesBanked)", x: leftX, y: H - 432 * s, size: 14 * s, style: .display,
                       color: color(0.45, 1.0, 0.65), glowStrength: 0.45)
        }

        // Right panel: Wave, Cities & Battery Reserve Summary
        h.text("WAVE", x: rightX, y: H - 76 * s, size: 15 * s, style: .body, align: .center, color: label, tracking: 2.5 * s)
        h.glowText("\(engine.wave)", x: rightX, y: H - 118 * s, size: 40 * s, style: .display, color: pal.hudAccent.tint, glowStrength: 0.55)
        h.text(pal.name.uppercased(), x: rightX, y: H - 146 * s, size: 13 * s, style: .body, align: .center, color: pal.groundHighlight.tint, tracking: 1.5 * s)

        h.text("CITIES", x: rightX, y: H - 204 * s, size: 14 * s, style: .body, align: .center, color: label, tracking: 2.5 * s)
        for i in 0..<6 {
            let row = i / 3, col = i % 3
            let cx = rightX + (Float(col) - 1.0) * 44 * s
            let cy = H - 234 * s - Float(row) * 28 * s
            let alive = engine.cities[i].alive
            h.sprite(alive ? "cityIntact" : "cityRuined", x: cx, y: cy, w: 30 * s, h: 20 * s,
                     color: alive ? pal.cityPrimary.tint : color(0.45, 0.3, 0.3, 0.6))
        }

        h.text("BATTERIES", x: rightX, y: H - 322 * s, size: 14 * s, style: .body, align: .center, color: label, tracking: 2 * s)
        for silo in engine.silos {
            let y = H - 350 * s - Float(silo.slot.rawValue) * 24 * s
            let statusCol = !silo.alive ? color(0.85, 0.25, 0.25) : (silo.isLowAmmo ? color(1, 0.85, 0.25) : color(0.45, 0.96, 1.0))
            let val = silo.alive ? String(format: "%02d", silo.ammo) : "OUT"
            h.text(silo.slot.label, x: rightX - 54 * s, y: y, size: 14 * s, style: .mono, color: label)
            h.text(val, x: rightX + 54 * s, y: y, size: 15 * s, style: .mono, align: .right, color: statusCol)
        }

        drawControls(into: &h, x: rightX, y: 205 * s, s: s)
        h.text("M mute   G \(displayMode.title.lowercased())   Esc pause", x: W / 2, y: 12 * s, size: 13 * s, style: .body,
               align: .center, color: color(0.60, 0.66, 0.74), tracking: 1 * s)

        if let bn = banner { drawBanner(bn, into: &h, W: W, H: H, s: s) }
    }

    private func drawCenterPhaseOverlays(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = max(0.65, min(1.5, H / 900))
        if case let .bonusTally(st) = engine.phase {
            h.rect(x: W / 2 - 220 * s, y: H * 0.44 - 110 * s, w: 440 * s, h: 250 * s, color: RGBA(0.02, 0.03, 0.07, 0.78))
            h.glowText("BONUS POINTS", x: W / 2, y: H * 0.44 + 92 * s, size: 32 * s, style: .display,
                       color: palette.hudAccent.tint, glowStrength: 0.55, tracking: 4 * s)

            let my = H * 0.44 + 34 * s
            let showM = min(st.missilesCounted, 14)
            for i in 0..<showM {
                h.sprite("abmStock", x: W / 2 - 150 * s + Float(i) * 12 * s, y: my + 8 * s, w: 9 * s, h: 16 * s)
            }
            h.text("MISSILES  +\(st.missilePointsAdded)", x: W / 2 + 170 * s, y: my, size: 17 * s, style: .mono, align: .right,
                   color: color(0.45, 0.96, 1.0))

            let cy = H * 0.44 - 22 * s
            for i in 0..<st.citiesCounted {
                h.sprite("cityIntact", x: W / 2 - 145 * s + Float(i) * 34 * s, y: cy + 8 * s, w: 28 * s, h: 18 * s,
                         color: palette.cityPrimary.tint)
            }
            h.text("CITIES  +\(st.cityPointsAdded)", x: W / 2 + 170 * s, y: cy, size: 17 * s, style: .mono, align: .right,
                   color: color(1, 0.88, 0.35))

            if st.phase == .bonusCityBanner {
                h.glowText("BONUS CITY RESTORED!", x: W / 2, y: H * 0.44 - 80 * s, size: 22 * s, style: .display,
                           color: color(0.45, 1.0, 0.65), glowStrength: 0.7)
            }
        } else if case .gameOverBlast = engine.phase {
            h.glowText("THE END", x: W / 2, y: H * 0.52, size: 78 * s, style: .display, color: color(1, 0.35, 0.25), glowStrength: 0.95, tracking: 10 * s)
        } else if case .gameOverScreen = engine.phase {
            h.glowText("THE END", x: W / 2, y: H * 0.52, size: 72 * s, style: .display, color: palette.hudPrimary.tint, glowStrength: 0.85, tracking: 10 * s)
        }
    }

    private func drawBanner(_ bn: Banner, into h: inout SpriteBatch, W: Float, H: Float, s: Float) {
        let inT = Float(min(1, bn.time * 4)), outT = Float(min(1, (bn.duration - bn.time) * 3))
        let a = min(inT, outT)
        let y = H * 0.56
        h.glowText(bn.title, x: W / 2, y: y, size: 36 * s, style: .display, color: bn.tint * a, glowStrength: 0.55, tracking: 5 * s)
        if !bn.subtitle.isEmpty {
            h.text(bn.subtitle, x: W / 2, y: y - 36 * s, size: 16 * s, style: .body, align: .center,
                   color: color(0.92, 0.95, 1.0) * a, tracking: 2.5 * s)
        }
    }

    // MARK: - Title & Menus

    private func drawMenuPanel(title: String, items: [String], into h: inout SpriteBatch, W: Float, H: Float) {
        let s = max(0.65, min(1.5, H / 900))
        h.rect(x: 0, y: 0, w: W, h: H, color: RGBA(0, 0, 0, 0.60))
        h.glowText(title, x: W / 2, y: H * 0.65, size: 54 * s, style: .display, color: color(0.45, 0.95, 1.0), glowStrength: 0.55, tracking: 10 * s)
        drawMenuItems(items, into: &h, W: W, topY: H * 0.52, s: s)
    }

    private func drawMenuItems(_ items: [String], into h: inout SpriteBatch, W: Float, topY: Float, s: Float) {
        menuRects = []
        for (i, item) in items.enumerated() {
            let y = topY - Float(i) * 42 * s
            let sel = i == menuIndex
            let tw = h.textWidth(item, size: 22 * s, style: .display, tracking: 2.5 * s)
            menuRects.append(CGRect(x: CGFloat(W / 2 - tw / 2 - 30 * s), y: CGFloat(y - 12 * s),
                                    width: CGFloat(tw + 60 * s), height: CGFloat(36 * s)))
            if sel {
                let pulse = 0.75 + 0.25 * sinf(Float(time) * 6)
                h.segment("vignetteBar", from: SIMD2(W / 2 - tw / 2 - 60 * s, y + 9 * s), to: SIMD2(W / 2 + tw / 2 + 60 * s, y + 9 * s),
                          thickness: 30 * s, color: glow(color(0.24, 0.80, 1.0), 0.42 * pulse))
                h.text("›", x: W / 2 - tw / 2 - 24 * s, y: y, size: 22 * s, style: .display, align: .center, color: color(0.45, 0.96, 1.0))
            }
            h.text(item, x: W / 2, y: y, size: 22 * s, style: .display, align: .center,
                   color: sel ? color(1, 1, 1) : color(0.65, 0.70, 0.78), tracking: 2.5 * s)
        }
    }

    private func drawTitle(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = max(0.60, min(1.5, H / 900))
        let a = arenaRect
        h.rect(x: Float(a.minX), y: Float(a.minY), w: Float(a.width), h: Float(a.height), color: RGBA(0, 0, 0, 0.42))

        let logoW = min(Float(a.width) * 0.90, 920 * s), logoH = logoW * 280 / 1200
        let ly = H * 0.78
        h.sprite("dot", x: W / 2, y: ly, w: logoW * 1.25, h: logoH * 1.4, color: glow(color(0.24, 0.85, 1.0), 0.22))
        h.sprite("logo", x: W / 2, y: ly, w: logoW, h: logoH)
        h.text("DEFEND THE CITIES.  HOLD THE SKY.", x: W / 2 + 1.5, y: ly - logoH * 0.56 - 1.5, size: 15 * s, style: .body, align: .center,
               color: RGBA(0, 0, 0, 0.85), tracking: 5 * s)
        h.text("DEFEND THE CITIES.  HOLD THE SKY.", x: W / 2, y: ly - logoH * 0.56, size: 15 * s, style: .body, align: .center,
               color: color(1, 0.88, 0.56), tracking: 5 * s)
        drawMenuItems(titleItems(), into: &h, W: W, topY: H * 0.52, s: s)

        // Left command panel: Threats & Scoring Legend
        let leftX = Float(a.minX) / 2, rightX = (Float(a.maxX) + W) / 2
        h.text("THREATS & POINTS", x: leftX, y: H * 0.74, size: 15 * s, style: .display, align: .center, color: color(0.45, 0.95, 1.0), tracking: 3 * s)
        let rows: [(String, Float, String)] = [
            ("icbmHead", 22, "ICBM   \(ScoringRules.icbmPoints)"),
            ("bomber", 34, "Bomber   \(ScoringRules.flyerPoints)"),
            ("satellite", 28, "Satellite   \(ScoringRules.flyerPoints)"),
            ("smartBomb", 24, "Smart Bomb   \(ScoringRules.smartBombPoints)"),
            ("cityIntact", 32, "City Saved   \(ScoringRules.survivingCityPoints)")
        ]
        for (i, r) in rows.enumerated() {
            let y = H * 0.74 - 50 * s - Float(i) * 48 * s
            h.sprite(r.0, x: leftX - 66 * s, y: y + 6 * s, w: r.1 * s, h: r.1 * s * (r.0 == "bomber" ? 0.55 : 1.0))
            h.text(r.2, x: leftX - 42 * s, y: y, size: 13.5 * s, style: .body, color: color(0.92, 0.95, 0.98))
        }
        h.text("Delta (Center) is fastest.", x: leftX, y: H * 0.74 - 314 * s, size: 12 * s, style: .body,
               align: .center, color: color(0.76, 0.82, 0.90))
        h.text("Bonus City every 10,000 pts.", x: leftX, y: H * 0.74 - 334 * s, size: 12 * s, style: .body,
               align: .center, color: color(0.55, 0.95, 0.72))

        if Int(time / 8) % 2 == 1 {
            h.text("HIGH SCORES", x: rightX, y: H * 0.74, size: 15 * s, style: .display, align: .center,
                   color: color(1, 0.82, 0.35), tracking: 3 * s)
            for (i, e) in engine.highScoreStore.entries.prefix(8).enumerated() {
                let y = H * 0.74 - 36 * s - Float(i) * 26 * s
                h.text("\(i + 1). \(e.initials)", x: rightX - 72 * s, y: y, size: 14.5 * s, style: .mono, color: color(0.88, 0.92, 0.96))
                h.text("\(e.score)", x: rightX + 72 * s, y: y, size: 14.5 * s, style: .mono, align: .right, color: color(0.45, 0.95, 1.0))
            }
        } else {
            drawControls(into: &h, x: rightX, y: H * 0.74, s: s)
        }
        h.text("M mute   G display   F full screen   Esc pause", x: W / 2, y: 12 * s, size: 12.5 * s, style: .body,
               align: .center, color: color(0.60, 0.66, 0.74), tracking: 1 * s)
    }

    private func drawControls(into h: inout SpriteBatch, x: Float, y: Float, s: Float) {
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
        h.text(heading, x: x, y: y, size: 15 * s, style: .display, align: .center, color: color(0.45, 0.92, 1.0), tracking: 3 * s)
        for (i, r) in rows.enumerated() {
            let yy = y - 34 * s - Float(i) * 44 * s
            h.text(r.0.uppercased(), x: x, y: yy, size: 13 * s, style: .body, align: .center, color: color(0.74, 0.80, 0.88), tracking: 2 * s)
            h.text(r.1, x: x, y: yy - 18 * s, size: 14 * s, style: .body, align: .center, color: color(0.95, 0.97, 1.0))
        }
    }

    private func drawInitials(into h: inout SpriteBatch, W: Float, H: Float) {
        guard case let .highScoreEntry(state) = engine.phase else { return }
        let s = max(0.65, min(1.5, H / 900))
        h.rect(x: 0, y: 0, w: W, h: H, color: RGBA(0, 0, 0, 0.55))
        h.glowText("NEW HIGH SCORE", x: W / 2, y: H * 0.68, size: 50 * s, style: .display, color: color(0.45, 0.95, 1.0),
                   glowStrength: 0.65, tracking: 8 * s)
        h.text("\(state.score)", x: W / 2, y: H * 0.60, size: 34 * s, style: .mono, align: .center, color: color(1, 1, 1))
        let letters = Array(state.initialsString)
        for i in 0..<3 {
            let x = W / 2 + Float(i - 1) * 80 * s
            let sel = i == state.activeSlot
            let pulse: Float = sel ? 0.7 + 0.3 * sinf(Float(time) * 8) : 0.4
            h.rect(x: x - 30 * s, y: H * 0.42 - 14 * s, w: 60 * s, h: 4 * s, color: glow(color(0.45, 0.95, 1.0), 1.5 * pulse))
            h.glowText(String(letters[i]), x: x, y: H * 0.42, size: 64 * s, style: .display,
                       color: sel ? color(1, 1, 1) : color(0.75, 0.80, 0.88), glowStrength: sel ? 0.5 : 0.1)
        }
        h.text("Type your initials, or use ↑ ↓ ← →.  Return to advance.", x: W / 2, y: H * 0.30, size: 18 * s, style: .body,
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
