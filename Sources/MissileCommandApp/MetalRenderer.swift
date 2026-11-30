import AppKit
import Foundation
import Metal
import MetalKit
import MissileCommandCore
import simd

@MainActor
public final class MetalRenderer: NSObject {
    public let device: MTLDevice
    private let commandQueue: MTLCommandQueue

    private let sceneTexture: MTLTexture
    private let scenePipeline: MTLRenderPipelineState
    private let explosionPipeline: MTLRenderPipelineState
    private let postPipeline: MTLRenderPipelineState

    private var sceneVertices: [SceneVertex] = []
    private var explosionVertices: [ExplosionVertex] = []
    private var startTime: CFAbsoluteTime = CFAbsoluteTimeGetCurrent()

    public var displayMode: DisplayMode = .phosphorHD
    public var isMuted: Bool = false
    public var activeGlyphStyle: InputGlyphStyle = .keyboardMouse
    public var connectedControllerName: String?

    private let stars: [(x: Float, y: Float, phase: Float, size: Float)]

    public init?(device: MTLDevice, colorPixelFormat: MTLPixelFormat) {
        self.device = device
        guard let queue = device.makeCommandQueue() else { return nil }
        self.commandQueue = queue

        // Compile MSL shaders
        let library: MTLLibrary
        do {
            library = try device.makeLibrary(source: MetalShaderSource.source, options: nil)
        } catch {
            NSLog("MissileCommand Metal shader compile error: \(error)")
            return nil
        }

        // Offscreen 1600x1200 HDR 4:3 texture
        let texDesc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba16Float,
            width: 1600,
            height: 1200,
            mipmapped: false
        )
        texDesc.usage = [.renderTarget, .shaderRead]
        texDesc.storageMode = .private
        guard let offscreenTex = device.makeTexture(descriptor: texDesc) else { return nil }
        self.sceneTexture = offscreenTex

        // Scene pipeline
        let sceneDesc = MTLRenderPipelineDescriptor()
        sceneDesc.vertexFunction = library.makeFunction(name: "sceneVertex")
        sceneDesc.fragmentFunction = library.makeFunction(name: "sceneFragment")
        sceneDesc.colorAttachments[0].pixelFormat = .rgba16Float
        sceneDesc.colorAttachments[0].isBlendingEnabled = true
        sceneDesc.colorAttachments[0].sourceRGBBlendFactor = .sourceAlpha
        sceneDesc.colorAttachments[0].destinationRGBBlendFactor = .oneMinusSourceAlpha
        sceneDesc.colorAttachments[0].sourceAlphaBlendFactor = .one
        sceneDesc.colorAttachments[0].destinationAlphaBlendFactor = .oneMinusSourceAlpha

        // Explosion pipeline
        let expDesc = MTLRenderPipelineDescriptor()
        expDesc.vertexFunction = library.makeFunction(name: "explosionVertex")
        expDesc.fragmentFunction = library.makeFunction(name: "explosionFragment")
        expDesc.colorAttachments[0].pixelFormat = .rgba16Float
        expDesc.colorAttachments[0].isBlendingEnabled = true
        expDesc.colorAttachments[0].sourceRGBBlendFactor = .sourceAlpha
        expDesc.colorAttachments[0].destinationRGBBlendFactor = .oneMinusSourceAlpha
        expDesc.colorAttachments[0].sourceAlphaBlendFactor = .one
        expDesc.colorAttachments[0].destinationAlphaBlendFactor = .oneMinusSourceAlpha

        // Post-processing pipeline
        let postDesc = MTLRenderPipelineDescriptor()
        postDesc.vertexFunction = library.makeFunction(name: "postVertex")
        postDesc.fragmentFunction = library.makeFunction(name: "postFragment")
        postDesc.colorAttachments[0].pixelFormat = colorPixelFormat

        do {
            self.scenePipeline = try device.makeRenderPipelineState(descriptor: sceneDesc)
            self.explosionPipeline = try device.makeRenderPipelineState(descriptor: expDesc)
            self.postPipeline = try device.makeRenderPipelineState(descriptor: postDesc)
        } catch {
            NSLog("MissileCommand pipeline creation error: \(error)")
            return nil
        }

        // Deterministic faint starfield
        var generatedStars: [(x: Float, y: Float, phase: Float, size: Float)] = []
        var seed: UInt64 = 0x5EED_1980
        for _ in 0..<46 {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            let rx = Float((seed >> 16) & 0xFFFF) / 65535.0
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            let ry = Float((seed >> 16) & 0xFFFF) / 65535.0
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            let rp = Float((seed >> 16) & 0xFFFF) / 65535.0
            generatedStars.append((
                x: 20 + rx * 984,
                y: 72 + ry * 510,
                phase: rp * 6.283,
                size: 1.2 + (rp * 0.9)
            ))
        }
        self.stars = generatedStars

        super.init()
        sceneVertices.reserveCapacity(18_000)
        explosionVertices.reserveCapacity(512)
    }

    public static func playfieldRect(in bounds: CGRect) -> CGRect {
        guard bounds.width > 0 && bounds.height > 0 else { return .zero }
        let targetAspect: CGFloat = 4.0 / 3.0
        let viewAspect = bounds.width / bounds.height
        if viewAspect > targetAspect {
            let h = bounds.height
            let w = h * targetAspect
            return CGRect(x: bounds.midX - w * 0.5, y: bounds.minY, width: w, height: h)
        } else {
            let w = bounds.width
            let h = w / targetAspect
            return CGRect(x: bounds.minX, y: bounds.midY - h * 0.5, width: w, height: h)
        }
    }

    public func render(engine: GameEngine, in view: MTKView) {
        guard let drawable = view.currentDrawable,
              let renderPassDesc = view.currentRenderPassDescriptor,
              let commandBuffer = commandQueue.makeCommandBuffer()
        else { return }

        let now = Float(CFAbsoluteTimeGetCurrent() - startTime)
        buildFrameGeometry(engine: engine, time: now)

        // Pass 1: Render scene + explosions into 1600x1200 rgba16Float HDR texture
        let pass1Desc = MTLRenderPassDescriptor()
        pass1Desc.colorAttachments[0].texture = sceneTexture
        pass1Desc.colorAttachments[0].loadAction = .clear
        let sky = engine.currentPalette.sky
        pass1Desc.colorAttachments[0].clearColor = MTLClearColor(
            red: Double(sky.r),
            green: Double(sky.g),
            blue: Double(sky.b),
            alpha: 1.0
        )
        pass1Desc.colorAttachments[0].storeAction = .store

        if let enc1 = commandBuffer.makeRenderCommandEncoder(descriptor: pass1Desc) {
            if !sceneVertices.isEmpty {
                enc1.setRenderPipelineState(scenePipeline)
                let byteLen = sceneVertices.count * MemoryLayout<SceneVertex>.stride
                if let vb = device.makeBuffer(bytes: sceneVertices, length: byteLen, options: .storageModeShared) {
                    enc1.setVertexBuffer(vb, offset: 0, index: 0)
                    enc1.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: sceneVertices.count)
                }
            }

            if !explosionVertices.isEmpty {
                enc1.setRenderPipelineState(explosionPipeline)
                let byteLen = explosionVertices.count * MemoryLayout<ExplosionVertex>.stride
                if let eb = device.makeBuffer(bytes: explosionVertices, length: byteLen, options: .storageModeShared) {
                    enc1.setVertexBuffer(eb, offset: 0, index: 0)
                    enc1.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: explosionVertices.count)
                }
            }
            enc1.endEncoding()
        }

        // Pass 2: Post-process HDR texture onto drawable (4:3 centered, bloom + optional CRT)
        if let enc2 = commandBuffer.makeRenderCommandEncoder(descriptor: renderPassDesc) {
            let drawableSize = view.drawableSize
            let pf = Self.playfieldRect(in: CGRect(origin: .zero, size: drawableSize))
            let destRect = SIMD4<Float>(
                Float(pf.minX / max(1, drawableSize.width)),
                Float(pf.minY / max(1, drawableSize.height)),
                Float(pf.width / max(1, drawableSize.width)),
                Float(pf.height / max(1, drawableSize.height))
            )
            var uniforms = PostUniforms(
                destRect: destRect,
                displayMode: Int32(displayMode.rawValue),
                time: now,
                hitFlash: Float(engine.cityHitFlash)
            )
            enc2.setRenderPipelineState(postPipeline)
            enc2.setFragmentTexture(sceneTexture, index: 0)
            enc2.setFragmentBytes(&uniforms, length: MemoryLayout<PostUniforms>.stride, index: 0)
            enc2.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
            enc2.endEncoding()
        }

        commandBuffer.present(drawable)
        commandBuffer.commit()
    }

    // MARK: - Scene Construction

    private func buildFrameGeometry(engine: GameEngine, time: Float) {
        sceneVertices.removeAll(keepingCapacity: true)
        explosionVertices.removeAll(keepingCapacity: true)

        let palette = engine.currentPalette
        let shakeMag = Float(engine.screenShake)
        let shakeX = shakeMag > 0.05 ? sinf(time * 95.0) * shakeMag : 0
        let shakeY = shakeMag > 0.05 ? cosf(time * 112.0) * shakeMag * 0.7 : 0
        let shake = SIMD2<Float>(shakeX, shakeY)

        // 1. Subtle deep-space stars
        for star in stars {
            let pulse = 0.20 + 0.16 * sinf(time * 1.8 + star.phase)
            addRect(
                x: star.x + shake.x * 0.2,
                y: star.y + shake.y * 0.2,
                w: star.size,
                h: star.size,
                color: ColorRGBA(r: 0.72, g: 0.82, b: 1.0, a: pulse)
            )
        }

        // 2. HUD top bar separator
        addLine(
            a: SIMD2<Float>(16, Float(Playfield.hudBottom - 4)),
            b: SIMD2<Float>(Float(Playfield.width - 16), Float(Playfield.hudBottom - 4)),
            thickness: 1.5,
            color: palette.hudPrimary.withAlpha(0.35)
        )

        // 3. Terrain & Missile Silos & Cities
        drawTerrain(palette: palette, shake: shake)
        drawCities(engine: engine, palette: palette, shake: shake, time: time)
        drawSilos(engine: engine, palette: palette, shake: shake, time: time)

        // 4. Trails & Active Missiles
        drawEnemyMissiles(engine: engine, palette: palette, shake: shake, time: time)
        drawPlayerMissiles(engine: engine, palette: palette, shake: shake, time: time)
        drawSmartBombs(engine: engine, shake: shake, time: time)
        drawFlyers(engine: engine, palette: palette, shake: shake, time: time)

        // 5. Explosions & Sparks
        drawExplosions(engine: engine, palette: palette, shake: shake, time: time)
        drawSparks(engine: engine, shake: shake)

        // 6. Crosshair during active play
        switch engine.phase {
        case .playing, .waveIntro, .fastForwardDoom:
            if !engine.isPaused {
                drawCrosshair(pos: engine.crosshair, palette: palette, time: time)
            }
        default:
            break
        }

        // 7. Top HUD & Bottom Status Strip
        drawHUD(engine: engine, palette: palette, time: time)

        // 8. Phase Overlays
        switch engine.phase {
        case .title:
            drawTitleOverlay(engine: engine, palette: palette, time: time)
        case .waveIntro:
            drawWaveIntroOverlay(engine: engine, palette: palette, time: time)
        case let .bonusTally(tally):
            drawBonusTallyOverlay(engine: engine, tally: tally, palette: palette, time: time)
        case .gameOverBlast:
            drawTheEndOverlay(palette: palette, time: time)
        case let .highScoreEntry(entryState):
            drawHighScoreEntryOverlay(state: entryState, palette: palette, time: time)
        case .gameOverScreen:
            drawGameOverOverlay(engine: engine, palette: palette, time: time)
        default:
            break
        }

        if engine.isPaused {
            drawPauseOverlay(engine: engine, palette: palette)
        }
    }

    private func drawTerrain(palette: ArcadePalette, shake: SIMD2<Float>) {
        // Authentic 1980 terraced mountains with taller battery bases at x=92, 512, 932
        let profile: [(Float, Float)] = [
            (0, 666),
            (34, 650),
            (62, 636),
            (122, 636),
            (150, 666),
            (450, 666),
            (482, 636),
            (542, 636),
            (574, 666),
            (874, 666),
            (902, 636),
            (962, 636),
            (990, 650),
            (1024, 666)
        ]

        // Solid mountain fill down to bottom of playfield (y = 768)
        for i in 0..<(profile.count - 1) {
            let p0 = profile[i]
            let p1 = profile[i + 1]
            let a = SIMD2<Float>(p0.0, p0.1) + shake
            let b = SIMD2<Float>(p1.0, p1.1) + shake
            let c = SIMD2<Float>(p1.0, Float(Playfield.height)) + shake
            let d = SIMD2<Float>(p0.0, Float(Playfield.height)) + shake
            addQuad(a, b, c, d, color: palette.ground)
        }

        // Crisp illuminated top ridge
        for i in 0..<(profile.count - 1) {
            let a = SIMD2<Float>(profile[i].0, profile[i].1) + shake
            let b = SIMD2<Float>(profile[i + 1].0, profile[i + 1].1) + shake
            addLine(a: a, b: b, thickness: 2.5, color: palette.groundHighlight.scaled(1.15))
        }
    }

    private func drawCities(engine: GameEngine, palette: ArcadePalette, shake: SIMD2<Float>, time: Float) {
        for city in engine.cities {
            let cx = Float(city.position.x) + shake.x
            let cy = Float(city.position.y) + shake.y

            if city.alive {
                // Foundation plinth
                addRect(x: cx - 28, y: cy - 6, w: 56, h: 6, color: palette.cityAccent)
                // Multi-tower arcade skyline silhouette
                let towers: [(dx: Float, w: Float, h: Float)] = [
                    (-24, 8, 16),
                    (-14, 9, 25),
                    (-3, 10, 32),
                    (9, 8, 22),
                    (19, 7, 15)
                ]
                for (tIdx, t) in towers.enumerated() {
                    let tx = cx + t.dx
                    let ty = cy - 6 - t.h
                    let col = (tIdx % 2 == 0) ? palette.cityPrimary.scaled(1.12) : palette.cityAccent.scaled(1.1)
                    addRect(x: tx, y: ty, w: t.w, h: t.h, color: col)

                    // Tiny glowing Retina city windows
                    if t.h >= 20 {
                        let winColor = ColorRGBA(hex: 0xFFF2A6).scaled(1.1)
                        addRect(x: tx + 2, y: ty + 4, w: 2.5, h: 2.5, color: winColor)
                        addRect(x: tx + t.w - 4.5, y: ty + 4, w: 2.5, h: 2.5, color: winColor)
                        addRect(x: tx + 2, y: ty + 10, w: 2.5, h: 2.5, color: winColor)
                    }
                }
                // Spire on central skyscraper
                addRect(x: cx + 1, y: cy - 43, w: 2, h: 5, color: ColorRGBA.white.scaled(1.15))
            } else {
                // Smoking crater ruins
                let ruinColor = palette.groundHighlight.withAlpha(0.55)
                addRect(x: cx - 24, y: cy - 4, w: 48, h: 4, color: ruinColor)
                addRect(x: cx - 18, y: cy - 9, w: 7, h: 5, color: ruinColor)
                addRect(x: cx + 8, y: cy - 8, w: 9, h: 4, color: ruinColor)
                let ember = 0.35 + 0.25 * sinf(time * 5.0 + Float(city.index))
                addRect(x: cx - 4, y: cy - 5, w: 6, h: 3, color: ColorRGBA(r: 1.0, g: 0.35, b: 0.1, a: ember))
            }
        }
    }

    private func drawSilos(engine: GameEngine, palette: ArcadePalette, shake: SIMD2<Float>, time: Float) {
        let siloColor = palette.cityPrimary.scaled(1.1)
        let missileColor = palette.hudAccent.scaled(1.15)
        let blinkOn = Int(time * 5.0) % 2 == 0

        for silo in engine.silos {
            let sx = Float(silo.position.x) + shake.x
            let sy = Float(silo.position.y) + shake.y

            // Silo launcher collar
            addRect(x: sx - 12, y: sy - 2, w: 24, h: 4, color: silo.alive ? palette.groundHighlight : ColorRGBA(hex: 0x663333))

            if silo.alive && silo.ammo > 0 {
                // Classic 1-2-3-4 triangular ammo pyramid (top-to-bottom: 1, 2, 3, 4)
                let rows: [(count: Int, dy: Float)] = [
                    (1, 5),
                    (2, 13),
                    (3, 21),
                    (4, 29)
                ]
                var drawn = 0
                for row in rows {
                    let spacing: Float = 10.5
                    let startX = sx - Float(row.count - 1) * spacing * 0.5
                    for col in 0..<row.count {
                        if drawn >= silo.ammo { break }
                        let mx = startX + Float(col) * spacing
                        let my = sy + row.dy
                        // Crisp vertical missile icon
                        addRect(x: mx - 1.5, y: my, w: 3.0, h: 6.0, color: missileColor)
                        addRect(x: mx - 2.5, y: my + 4.0, w: 5.0, h: 2.0, color: siloColor)
                        drawn += 1
                    }
                }
            }

            // Status / label beneath silo
            let labelY: Float = 682 + shake.y
            if !silo.alive {
                if blinkOn {
                    ArcadeFont.emit("OUT", x: sx, y: labelY, pixelSize: 2.4, align: .center, color: ColorRGBA(hex: 0xFF3344)) { rx, ry, rw, rh, c in
                        self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
                    }
                }
            } else if silo.ammo == 0 {
                if blinkOn {
                    ArcadeFont.emit("OUT", x: sx, y: labelY, pixelSize: 2.4, align: .center, color: ColorRGBA(hex: 0xFF4444)) { rx, ry, rw, rh, c in
                        self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
                    }
                }
            } else if silo.ammo <= 3 {
                if blinkOn {
                    ArcadeFont.emit("LOW", x: sx, y: labelY, pixelSize: 2.4, align: .center, color: ColorRGBA(hex: 0xFFE033)) { rx, ry, rw, rh, c in
                        self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
                    }
                }
            } else {
                ArcadeFont.emit(silo.slot.label, x: sx, y: labelY + 2, pixelSize: 1.7, align: .center, color: palette.groundHighlight.withAlpha(0.72)) { rx, ry, rw, rh, c in
                    self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
                }
            }
        }
    }

    private func drawPlayerMissiles(engine: GameEngine, palette: ArcadePalette, shake: SIMD2<Float>, time: Float) {
        let trailColor = palette.playerTrail.scaled(1.18)
        let tipColor = ColorRGBA.white.scaled(1.35)
        let xColor = ColorRGBA(hex: 0xFFFFFF).scaled(1.15)

        for m in engine.playerMissiles {
            let a = SIMD2<Float>(Float(m.origin.x), Float(m.origin.y)) + shake
            let b = SIMD2<Float>(Float(m.pos.x), Float(m.pos.y)) + shake
            addLine(a: a, b: b, thickness: 2.2, color: trailColor)
            addRect(x: b.x - 2.2, y: b.y - 2.2, w: 4.4, h: 4.4, color: tipColor)

            // Crisp destination X marker
            let tx = Float(m.target.x) + shake.x
            let ty = Float(m.target.y) + shake.y
            let pulse = 4.5 + 0.8 * sinf(time * 24.0)
            addLine(a: SIMD2<Float>(tx - pulse, ty - pulse), b: SIMD2<Float>(tx + pulse, ty + pulse), thickness: 1.6, color: xColor)
            addLine(a: SIMD2<Float>(tx - pulse, ty + pulse), b: SIMD2<Float>(tx + pulse, ty - pulse), thickness: 1.6, color: xColor)
        }
    }

    private func drawEnemyMissiles(engine: GameEngine, palette: ArcadePalette, shake: SIMD2<Float>, time: Float) {
        let trailColor = palette.enemyTrail.scaled(1.18)
        let flash = Int(time * 16.0) % 2 == 0
        let headColor = flash ? ColorRGBA.white.scaled(1.4) : ColorRGBA(hex: 0xFFE642).scaled(1.25)

        for m in engine.enemyMissiles {
            let a = SIMD2<Float>(Float(m.origin.x), Float(m.origin.y)) + shake
            let b = SIMD2<Float>(Float(m.pos.x), Float(m.pos.y)) + shake
            addLine(a: a, b: b, thickness: 2.0, color: trailColor)
            addRect(x: b.x - 2.3, y: b.y - 2.3, w: 4.6, h: 4.6, color: headColor)
        }
    }

    private func drawSmartBombs(engine: GameEngine, shake: SIMD2<Float>, time: Float) {
        for sb in engine.smartBombs {
            // Glowing wake
            for i in 1..<sb.trailHistory.count {
                let p0 = sb.trailHistory[i - 1]
                let p1 = sb.trailHistory[i]
                let alpha = Float(i) / Float(sb.trailHistory.count) * 0.65
                addLine(
                    a: SIMD2<Float>(Float(p0.x), Float(p0.y)) + shake,
                    b: SIMD2<Float>(Float(p1.x), Float(p1.y)) + shake,
                    thickness: 1.8,
                    color: ColorRGBA(r: 0.25, g: 0.95, b: 1.0, a: alpha)
                )
            }

            let c = SIMD2<Float>(Float(sb.pos.x), Float(sb.pos.y)) + shake
            let colorIdx = Int(time * 14.0) % 3
            let outerColor: ColorRGBA = colorIdx == 0
                ? ColorRGBA(hex: 0x29F2FF).scaled(1.35)
                : (colorIdx == 1 ? ColorRGBA(hex: 0xFF3DF0).scaled(1.35) : ColorRGBA(hex: 0xFFE842).scaled(1.35))
            addDiamond(center: c, radius: 7.5, angle: Float(sb.spinAngle), color: outerColor)
            addDiamond(center: c, radius: 3.4, angle: Float(-sb.spinAngle), color: ColorRGBA.white.scaled(1.4))
        }
    }

    private func drawFlyers(engine: GameEngine, palette: ArcadePalette, shake: SIMD2<Float>, time: Float) {
        for flyer in engine.flyers {
            let cx = Float(flyer.pos.x) + shake.x
            let cy = Float(flyer.pos.y) + shake.y
            let c1 = palette.hudAccent.scaled(1.2)
            let c2 = palette.cityPrimary.scaled(1.2)

            switch flyer.kind {
            case .bomber:
                // Classic delta-wing retro bomber
                let dir: Float = flyer.vx >= 0 ? 1.0 : -1.0
                let p0 = SIMD2<Float>(cx + 16 * dir, cy)
                let p1 = SIMD2<Float>(cx - 12 * dir, cy - 10)
                let p2 = SIMD2<Float>(cx - 6 * dir, cy)
                let p3 = SIMD2<Float>(cx - 12 * dir, cy + 10)
                addTriangle(p0, p1, p2, color: c1)
                addTriangle(p0, p2, p3, color: c2)
                addRect(x: cx - 3, y: cy - 3, w: 6, h: 6, color: ColorRGBA.white.scaled(1.3))

            case .satellite:
                // Spinning killer satellite orb with rotating solar spokes
                let center = SIMD2<Float>(cx, cy)
                addRing(center: center, radius: 11.0, thickness: 2.4, segments: 14, color: c2)
                let a = Float(flyer.animPhase)
                for i in 0..<4 {
                    let ang = a + Float(i) * (.pi * 0.5)
                    let tip = center + SIMD2<Float>(cosf(ang), sinf(ang)) * 16.0
                    addLine(a: center, b: tip, thickness: 2.0, color: c1)
                }
                let blink = (Int(time * 12.0) % 2 == 0) ? ColorRGBA.white.scaled(1.4) : ColorRGBA(hex: 0xFF3355).scaled(1.3)
                addRect(x: cx - 3, y: cy - 3, w: 6, h: 6, color: blink)
            }
        }
    }

    private func drawExplosions(engine: GameEngine, palette: ArcadePalette, shake: SIMD2<Float>, time: Float) {
        let cycle = palette.explosionCycle
        for exp in engine.explosions {
            let r = Float(max(2.0, exp.radius))
            let cx = Float(exp.pos.x) + shake.x
            let cy = Float(exp.pos.y) + shake.y

            let speed = Int(time * 22.0) + exp.id
            let cCore = cycle[speed % cycle.count]
            let cMid = cycle[(speed + 1) % cycle.count]
            let cEdge = cycle[(speed + 2) % cycle.count]

            let vCore = SIMD4<Float>(cCore.r, cCore.g, cCore.b, 1.0)
            let vMid = SIMD4<Float>(cMid.r, cMid.g, cMid.b, 1.0)
            let vEdge = SIMD4<Float>(cEdge.r, cEdge.g, cEdge.b, 1.0)
            let phase = time + Float(exp.id) * 0.37
            let life = Float(exp.normalizedLife)

            let tl = ExplosionVertex(pos: SIMD2<Float>(cx - r, cy - r), localUV: SIMD2<Float>(-1, -1), colorCore: vCore, colorMid: vMid, colorEdge: vEdge, phase: phase, life: life)
            let tr = ExplosionVertex(pos: SIMD2<Float>(cx + r, cy - r), localUV: SIMD2<Float>(1, -1), colorCore: vCore, colorMid: vMid, colorEdge: vEdge, phase: phase, life: life)
            let br = ExplosionVertex(pos: SIMD2<Float>(cx + r, cy + r), localUV: SIMD2<Float>(1, 1), colorCore: vCore, colorMid: vMid, colorEdge: vEdge, phase: phase, life: life)
            let bl = ExplosionVertex(pos: SIMD2<Float>(cx - r, cy + r), localUV: SIMD2<Float>(-1, 1), colorCore: vCore, colorMid: vMid, colorEdge: vEdge, phase: phase, life: life)

            explosionVertices.append(contentsOf: [tl, tr, br, tl, br, bl])
        }
    }

    private func drawSparks(engine: GameEngine, shake: SIMD2<Float>) {
        for sp in engine.sparks {
            let alpha = Float(max(0.0, 1.0 - (sp.age / sp.lifetime)))
            let sz = Float(sp.size)
            addRect(
                x: Float(sp.pos.x) + shake.x - sz * 0.5,
                y: Float(sp.pos.y) + shake.y - sz * 0.5,
                w: sz,
                h: sz,
                color: sp.color.scaled(1.25, alpha: alpha)
            )
        }
    }

    private func drawCrosshair(pos: Vec2, palette: ArcadePalette, time: Float) {
        let x = Float(pos.x)
        let y = Float(pos.y)
        let col = palette.crosshair.scaled(1.25)
        let gap: Float = 3.5
        let arm: Float = 11.0
        addLine(a: SIMD2<Float>(x - arm, y), b: SIMD2<Float>(x - gap, y), thickness: 2.0, color: col)
        addLine(a: SIMD2<Float>(x + gap, y), b: SIMD2<Float>(x + arm, y), thickness: 2.0, color: col)
        addLine(a: SIMD2<Float>(x, y - arm), b: SIMD2<Float>(x, y - gap), thickness: 2.0, color: col)
        addLine(a: SIMD2<Float>(x, y + gap), b: SIMD2<Float>(x, y + arm), thickness: 2.0, color: col)

        let dotPulse = 0.75 + 0.25 * sinf(time * 12.0)
        addRect(x: x - 1.1, y: y - 1.1, w: 2.2, h: 2.2, color: palette.hudAccent.withAlpha(dotPulse))
    }

    private func drawHUD(engine: GameEngine, palette: ArcadePalette, time: Float) {
        let p1 = palette.hudPrimary.scaled(1.12)
        let p2 = palette.hudAccent.scaled(1.12)

        // Left: 1UP + Score
        ArcadeFont.emit("1UP", x: 30, y: 14, pixelSize: 2.4, align: .left, color: p1) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }
        ArcadeFont.emit("\(engine.score)", x: 30, y: 36, pixelSize: 2.8, align: .left, color: p2) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }

        // Center: HIGH SCORE
        ArcadeFont.emit("HIGH SCORE", x: 512, y: 14, pixelSize: 2.4, align: .center, color: p1) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }
        ArcadeFont.emit("\(engine.highScore)", x: 512, y: 36, pixelSize: 2.8, align: .center, color: p2) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }

        // Right: WAVE + Multiplier
        if engine.phase != .title {
            ArcadeFont.emit("WAVE \(engine.wave)", x: 994, y: 14, pixelSize: 2.4, align: .right, color: p1) { rx, ry, rw, rh, c in
                self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
            }
            ArcadeFont.emit("X\(engine.currentMultiplier)", x: 994, y: 36, pixelSize: 2.6, align: .right, color: p2) { rx, ry, rw, rh, c in
                self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
            }
        }

        // Bonus City live celebration toast
        if engine.bonusCityFlashTimer > 0 && (Int(time * 8.0) % 2 == 0) {
            ArcadeFont.emit("BONUS CITY!", x: 512, y: 78, pixelSize: 3.0, align: .center, color: ColorRGBA(hex: 0x3EF7FF).scaled(1.25)) { rx, ry, rw, rh, c in
                self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
            }
        }

        // Subtle bottom status bar (controller + display mode + mute)
        let inputText: String
        if let name = connectedControllerName {
            inputText = "PAD: \(name.uppercased())"
        } else {
            inputText = "KB + MOUSE"
        }
        ArcadeFont.emit(inputText, x: 24, y: 744, pixelSize: 1.6, align: .left, color: ColorRGBA(r: 0.72, g: 0.80, b: 0.92, a: 0.65)) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }

        let rightBadge = (isMuted ? "MUTED  |  " : "") + displayMode.title.uppercased()
        ArcadeFont.emit(rightBadge, x: 1000, y: 744, pixelSize: 1.6, align: .right, color: ColorRGBA(r: 0.72, g: 0.80, b: 0.92, a: 0.65)) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }
    }

    private func drawTitleOverlay(engine: GameEngine, palette: ArcadePalette, time: Float) {
        addRect(x: 162, y: 92, w: 700, h: 492, color: ColorRGBA(r: 0.01, g: 0.02, b: 0.05, a: 0.76))
        drawBoxBorder(x: 162, y: 92, w: 700, h: 492, thickness: 2.0, color: palette.cityPrimary.withAlpha(0.7))

        ArcadeFont.emit("MISSILE", x: 512, y: 118, pixelSize: 7.4, align: .center, color: palette.hudPrimary.scaled(1.2)) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }
        ArcadeFont.emit("COMMAND", x: 512, y: 182, pixelSize: 7.4, align: .center, color: palette.hudAccent.scaled(1.2)) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }

        ArcadeFont.emit("HIGH SCORES", x: 512, y: 256, pixelSize: 2.8, align: .center, color: palette.cityPrimary.scaled(1.1)) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }

        let entries = engine.highScoreStore.entries
        for (idx, entry) in entries.enumerated() {
            let rowY = 290 + Float(idx) * 26
            let col = idx == 0 ? palette.hudAccent.scaled(1.15) : ColorRGBA(hex: 0xD8E4FF)
            ArcadeFont.emit("\(idx + 1).", x: 290, y: rowY, pixelSize: 2.2, align: .left, color: col) { rx, ry, rw, rh, c in
                self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
            }
            ArcadeFont.emit(entry.initials, x: 356, y: rowY, pixelSize: 2.2, align: .left, color: col) { rx, ry, rw, rh, c in
                self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
            }
            ArcadeFont.emit("\(entry.score)", x: 640, y: rowY, pixelSize: 2.2, align: .right, color: col) { rx, ry, rw, rh, c in
                self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
            }
            ArcadeFont.emit("W\(entry.wave)", x: 734, y: rowY, pixelSize: 2.0, align: .right, color: palette.cityPrimary.withAlpha(0.85)) { rx, ry, rw, rh, c in
                self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
            }
        }

        if Int(time * 2.4) % 2 == 0 {
            let startPrompt: String
            switch activeGlyphStyle {
            case .playStation:
                startPrompt = "PRESS CROSS (X) TO START"
            case .xbox:
                startPrompt = "PRESS A TO START"
            case .keyboardMouse:
                startPrompt = "CLICK OR PRESS SPACE TO START"
            }
            ArcadeFont.emit(startPrompt, x: 512, y: 516, pixelSize: 2.8, align: .center, color: ColorRGBA.white.scaled(1.2)) { rx, ry, rw, rh, c in
                self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
            }
        }

        ArcadeFont.emit("P PAUSE   G DISPLAY MODE   M MUTE   F FULLSCREEN", x: 512, y: 556, pixelSize: 1.7, align: .center, color: ColorRGBA(hex: 0x99B2D9)) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }
    }

    private func drawWaveIntroOverlay(engine: GameEngine, palette: ArcadePalette, time: Float) {
        ArcadeFont.emit("PLAYER 1", x: 512, y: 210, pixelSize: 3.4, align: .center, color: palette.hudPrimary.scaled(1.2)) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }
        ArcadeFont.emit("WAVE \(engine.wave)   X\(engine.currentMultiplier) POINTS", x: 512, y: 256, pixelSize: 3.0, align: .center, color: palette.hudAccent.scaled(1.2)) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }

        if Int(time * 6.0) % 2 == 0 {
            ArcadeFont.emit("DEFEND CITIES", x: 512, y: 312, pixelSize: 3.6, align: .center, color: palette.cityPrimary.scaled(1.2)) { rx, ry, rw, rh, c in
                self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
            }

            // Downward arrows pointing at surviving cities
            for city in engine.cities where city.alive {
                let cx = Float(city.position.x)
                let tipY: Float = 610
                addLine(a: SIMD2<Float>(cx, tipY - 34), b: SIMD2<Float>(cx, tipY), thickness: 2.5, color: palette.hudAccent)
                addLine(a: SIMD2<Float>(cx - 9, tipY - 12), b: SIMD2<Float>(cx, tipY), thickness: 2.5, color: palette.hudAccent)
                addLine(a: SIMD2<Float>(cx + 9, tipY - 12), b: SIMD2<Float>(cx, tipY), thickness: 2.5, color: palette.hudAccent)
            }
        }
    }

    private func drawBonusTallyOverlay(engine: GameEngine, tally: BonusTallyState, palette: ArcadePalette, time: Float) {
        addRect(x: 202, y: 185, w: 620, h: 270, color: ColorRGBA(r: 0.01, g: 0.02, b: 0.05, a: 0.82))
        drawBoxBorder(x: 202, y: 185, w: 620, h: 270, thickness: 2.0, color: palette.hudAccent.withAlpha(0.75))

        ArcadeFont.emit("BONUS POINTS", x: 512, y: 210, pixelSize: 3.6, align: .center, color: palette.hudPrimary.scaled(1.2)) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }

        // Row 1: Unused Missiles
        ArcadeFont.emit("\(tally.missilePointsAdded)", x: 328, y: 266, pixelSize: 2.8, align: .right, color: palette.hudAccent.scaled(1.15)) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }
        let maxDrawMissiles = min(tally.missilesCounted, 22)
        for i in 0..<maxDrawMissiles {
            let mx = 360 + Float(i) * 16
            addRect(x: mx, y: 268, w: 4, h: 14, color: palette.cityPrimary.scaled(1.2))
            addRect(x: mx - 2, y: 278, w: 8, h: 4, color: palette.hudAccent)
        }
        if tally.missilesCounted > 22 {
            ArcadeFont.emit("+\(tally.missilesCounted - 22)", x: 724, y: 268, pixelSize: 2.2, align: .left, color: palette.cityPrimary) { rx, ry, rw, rh, c in
                self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
            }
        }

        // Row 2: Surviving Cities
        ArcadeFont.emit("\(tally.cityPointsAdded)", x: 328, y: 326, pixelSize: 2.8, align: .right, color: palette.hudAccent.scaled(1.15)) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }
        for i in 0..<tally.citiesCounted {
            let cx = 366 + Float(i) * 58
            addRect(x: cx, y: 342, w: 36, h: 6, color: palette.cityAccent)
            addRect(x: cx + 4, y: 330, w: 7, h: 12, color: palette.cityPrimary)
            addRect(x: cx + 14, y: 322, w: 8, h: 20, color: palette.cityPrimary.scaled(1.15))
            addRect(x: cx + 25, y: 332, w: 7, h: 10, color: palette.cityAccent)
        }

        if tally.bonusCityRestoredIndex != nil && Int(time * 8.0) % 2 == 0 {
            ArcadeFont.emit("BONUS CITY RESTORED!", x: 512, y: 398, pixelSize: 3.0, align: .center, color: ColorRGBA(hex: 0x3EF7FF).scaled(1.25)) { rx, ry, rw, rh, c in
                self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
            }
        }
    }

    private func drawTheEndOverlay(palette: ArcadePalette, time: Float) {
        let pulse = Int(time * 10.0) % 2 == 0
        let col = pulse ? ColorRGBA.white.scaled(1.35) : palette.hudPrimary.scaled(1.3)
        ArcadeFont.emit("THE END", x: 512, y: 316, pixelSize: 8.6, align: .center, color: col) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }
    }

    private func drawHighScoreEntryOverlay(state: HighScoreEntryState, palette: ArcadePalette, time: Float) {
        addRect(x: 212, y: 170, w: 600, h: 350, color: ColorRGBA(r: 0.01, g: 0.02, b: 0.05, a: 0.88))
        drawBoxBorder(x: 212, y: 170, w: 600, h: 350, thickness: 2.2, color: palette.hudAccent)

        ArcadeFont.emit("NEW HIGH SCORE!", x: 512, y: 202, pixelSize: 3.8, align: .center, color: palette.hudAccent.scaled(1.2)) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }
        ArcadeFont.emit("SCORE \(state.score)   WAVE \(state.wave)", x: 512, y: 254, pixelSize: 2.6, align: .center, color: palette.cityPrimary.scaled(1.1)) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }
        ArcadeFont.emit("ENTER YOUR INITIALS", x: 512, y: 302, pixelSize: 2.4, align: .center, color: ColorRGBA.white) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }

        let blink = Int(time * 5.0) % 2 == 0
        for slot in 0..<3 {
            let cx = 422 + Float(slot) * 90
            let ch = String(HighScoreEntryState.alphabet[state.letters[slot]])
            let isActive = slot == state.activeSlot
            let col = isActive ? palette.hudAccent.scaled(1.3) : ColorRGBA.white
            if isActive {
                drawBoxBorder(x: cx - 30, y: 344, w: 60, h: 64, thickness: 2.2, color: blink ? palette.cityPrimary : palette.hudAccent)
            }
            ArcadeFont.emit(ch, x: cx, y: 356, pixelSize: 5.6, align: .center, color: col) { rx, ry, rw, rh, c in
                self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
            }
        }

        let hint: String
        switch activeGlyphStyle {
        case .playStation:
            hint = "D-PAD LETTER/SLOT   CROSS NEXT   CIRCLE BACK"
        case .xbox:
            hint = "D-PAD LETTER/SLOT   A NEXT   B BACK"
        case .keyboardMouse:
            hint = "TYPE INITIALS OR ARROWS + RETURN TO SAVE"
        }
        ArcadeFont.emit(hint, x: 512, y: 468, pixelSize: 1.8, align: .center, color: ColorRGBA(hex: 0x99B2D9)) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }
    }

    private func drawGameOverOverlay(engine: GameEngine, palette: ArcadePalette, time: Float) {
        addRect(x: 182, y: 120, w: 660, h: 455, color: ColorRGBA(r: 0.01, g: 0.02, b: 0.05, a: 0.86))
        drawBoxBorder(x: 182, y: 120, w: 660, h: 455, thickness: 2.2, color: palette.hudPrimary)

        ArcadeFont.emit("GAME OVER", x: 512, y: 148, pixelSize: 5.2, align: .center, color: palette.hudPrimary.scaled(1.2)) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }
        ArcadeFont.emit("FINAL SCORE \(engine.score)   WAVE \(engine.wave)", x: 512, y: 206, pixelSize: 2.4, align: .center, color: palette.hudAccent.scaled(1.15)) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }

        ArcadeFont.emit("HIGH SCORES", x: 512, y: 248, pixelSize: 2.4, align: .center, color: palette.cityPrimary) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }

        for (idx, entry) in engine.highScoreStore.entries.enumerated() {
            let rowY = 280 + Float(idx) * 25
            let col = entry.score == engine.score ? palette.hudAccent.scaled(1.2) : ColorRGBA(hex: 0xD8E4FF)
            ArcadeFont.emit("\(idx + 1).", x: 300, y: rowY, pixelSize: 2.0, align: .left, color: col) { rx, ry, rw, rh, c in
                self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
            }
            ArcadeFont.emit(entry.initials, x: 360, y: rowY, pixelSize: 2.0, align: .left, color: col) { rx, ry, rw, rh, c in
                self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
            }
            ArcadeFont.emit("\(entry.score)", x: 634, y: rowY, pixelSize: 2.0, align: .right, color: col) { rx, ry, rw, rh, c in
                self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
            }
            ArcadeFont.emit("W\(entry.wave)", x: 724, y: rowY, pixelSize: 1.8, align: .right, color: palette.cityPrimary.withAlpha(0.85)) { rx, ry, rw, rh, c in
                self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
            }
        }

        if Int(time * 2.4) % 2 == 0 {
            let prompt: String
            switch activeGlyphStyle {
            case .playStation: prompt = "PRESS CROSS (X) TO PLAY AGAIN"
            case .xbox: prompt = "PRESS A TO PLAY AGAIN"
            case .keyboardMouse: prompt = "CLICK OR PRESS SPACE TO PLAY AGAIN"
            }
            ArcadeFont.emit(prompt, x: 512, y: 520, pixelSize: 2.6, align: .center, color: ColorRGBA.white.scaled(1.2)) { rx, ry, rw, rh, c in
                self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
            }
        }
    }

    private func drawPauseOverlay(engine: GameEngine, palette: ArcadePalette) {
        addRect(x: 0, y: 0, w: Float(Playfield.width), h: Float(Playfield.height), color: ColorRGBA(r: 0, g: 0, b: 0, a: 0.56))
        addRect(x: 202, y: 175, w: 620, h: 380, color: ColorRGBA(r: 0.02, g: 0.03, b: 0.08, a: 0.94))
        drawBoxBorder(x: 202, y: 175, w: 620, h: 380, thickness: 2.2, color: palette.cityPrimary)

        ArcadeFont.emit("PAUSED", x: 512, y: 204, pixelSize: 4.8, align: .center, color: palette.hudAccent.scaled(1.2)) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }

        let lines: [String]
        switch activeGlyphStyle {
        case .playStation:
            lines = [
                "STICKS / D-PAD : AIM CROSSHAIR",
                "L1 / L2 / SQUARE : FIRE ALPHA (LEFT)",
                "TRIANGLE / L3 / R3 : FIRE DELTA (FAST)",
                "R1 / R2 / CIRCLE : FIRE OMEGA (RIGHT)",
                "CROSS : SMART NEAREST SILO",
                "OPTIONS : RESUME"
            ]
        case .xbox:
            lines = [
                "STICKS / D-PAD : AIM CROSSHAIR",
                "LB / LT / X : FIRE ALPHA (LEFT)",
                "Y / L3 / R3 : FIRE DELTA (FAST)",
                "RB / RT / B : FIRE OMEGA (RIGHT)",
                "A : SMART NEAREST SILO",
                "MENU : RESUME"
            ]
        case .keyboardMouse:
            lines = [
                "MOUSE / ARROWS : AIM CROSSHAIR",
                "LEFT CLICK / SPACE : SMART NEAREST",
                "RIGHT CLICK / S / 2 : DELTA (FAST)",
                "A / 1 : ALPHA     D / 3 : OMEGA",
                "G : DISPLAY MODE  (\(displayMode.title.uppercased()))",
                "P / ESC : RESUME   M : MUTE"
            ]
        }

        for (idx, line) in lines.enumerated() {
            ArcadeFont.emit(line, x: 512, y: 274 + Float(idx) * 32, pixelSize: 2.0, align: .center, color: ColorRGBA(hex: 0xD8E4FF)) { rx, ry, rw, rh, c in
                self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
            }
        }

        ArcadeFont.emit("WAVE \(engine.wave)   SCORE \(engine.score)", x: 512, y: 500, pixelSize: 2.2, align: .center, color: palette.cityPrimary) { rx, ry, rw, rh, c in
            self.addRect(x: rx, y: ry, w: rw, h: rh, color: c)
        }
    }

    // MARK: - Low-Level Geometry Emitters

    private func addRect(x: Float, y: Float, w: Float, h: Float, color: ColorRGBA) {
        let c = SIMD4<Float>(color.r, color.g, color.b, color.a)
        let p0 = SIMD2<Float>(x, y)
        let p1 = SIMD2<Float>(x + w, y)
        let p2 = SIMD2<Float>(x + w, y + h)
        let p3 = SIMD2<Float>(x, y + h)
        sceneVertices.append(SceneVertex(pos: p0, color: c))
        sceneVertices.append(SceneVertex(pos: p1, color: c))
        sceneVertices.append(SceneVertex(pos: p2, color: c))
        sceneVertices.append(SceneVertex(pos: p0, color: c))
        sceneVertices.append(SceneVertex(pos: p2, color: c))
        sceneVertices.append(SceneVertex(pos: p3, color: c))
    }

    private func addQuad(_ a: SIMD2<Float>, _ b: SIMD2<Float>, _ c: SIMD2<Float>, _ d: SIMD2<Float>, color: ColorRGBA) {
        let col = SIMD4<Float>(color.r, color.g, color.b, color.a)
        sceneVertices.append(SceneVertex(pos: a, color: col))
        sceneVertices.append(SceneVertex(pos: b, color: col))
        sceneVertices.append(SceneVertex(pos: c, color: col))
        sceneVertices.append(SceneVertex(pos: a, color: col))
        sceneVertices.append(SceneVertex(pos: c, color: col))
        sceneVertices.append(SceneVertex(pos: d, color: col))
    }

    private func addTriangle(_ a: SIMD2<Float>, _ b: SIMD2<Float>, _ c: SIMD2<Float>, color: ColorRGBA) {
        let col = SIMD4<Float>(color.r, color.g, color.b, color.a)
        sceneVertices.append(SceneVertex(pos: a, color: col))
        sceneVertices.append(SceneVertex(pos: b, color: col))
        sceneVertices.append(SceneVertex(pos: c, color: col))
    }

    private func addLine(a: SIMD2<Float>, b: SIMD2<Float>, thickness: Float, color: ColorRGBA) {
        let delta = b - a
        let len = simd_length(delta)
        guard len > 0.001 else { return }
        let dir = delta / len
        let normal = SIMD2<Float>(-dir.y, dir.x) * (thickness * 0.5)
        addQuad(a + normal, b + normal, b - normal, a - normal, color: color)
    }

    private func addDiamond(center: SIMD2<Float>, radius: Float, angle: Float, color: ColorRGBA) {
        let pts = (0..<4).map { i -> SIMD2<Float> in
            let a = angle + Float(i) * (.pi * 0.5)
            return center + SIMD2<Float>(cosf(a), sinf(a)) * radius
        }
        addQuad(pts[0], pts[1], pts[2], pts[3], color: color)
    }

    private func addRing(center: SIMD2<Float>, radius: Float, thickness: Float, segments: Int, color: ColorRGBA) {
        for i in 0..<segments {
            let a0 = (Float(i) / Float(segments)) * 2.0 * .pi
            let a1 = (Float(i + 1) / Float(segments)) * 2.0 * .pi
            let p0 = center + SIMD2<Float>(cosf(a0), sinf(a0)) * radius
            let p1 = center + SIMD2<Float>(cosf(a1), sinf(a1)) * radius
            addLine(a: p0, b: p1, thickness: thickness, color: color)
        }
    }

    private func drawBoxBorder(x: Float, y: Float, w: Float, h: Float, thickness: Float, color: ColorRGBA) {
        addLine(a: SIMD2<Float>(x, y), b: SIMD2<Float>(x + w, y), thickness: thickness, color: color)
        addLine(a: SIMD2<Float>(x + w, y), b: SIMD2<Float>(x + w, y + h), thickness: thickness, color: color)
        addLine(a: SIMD2<Float>(x + w, y + h), b: SIMD2<Float>(x, y + h), thickness: thickness, color: color)
        addLine(a: SIMD2<Float>(x, y + h), b: SIMD2<Float>(x, y), thickness: thickness, color: color)
    }
}
