import AppKit
import BBCFrame
import ImageIO
import Metal
import MissileCommandCore
import UniformTypeIdentifiers

/// Renders staged screenshots headlessly (`MissileCommandApp --snapshot <dir>`).
enum Snapshot {
    static func run(outputDirectory: String) {
        guard let device = MTLCreateSystemDefaultDevice(), let renderer = Renderer(device: device) else {
            print("snapshot: no Metal device")
            return
        }
        let dir = URL(fileURLWithPath: outputDirectory)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let audio = AudioEngine()
        audio.masterMuted = true
        let input = InputManager()
        let scene = GameScene(renderer: renderer, audio: audio, input: input)
        // The BBC frame at 2x: a 2048 x 1536 picture over the 128-pixel strip.
        let points = FrameLayout.logical
        let px = (w: 2048, h: 1664)
        let layout = FrameLayout.fit(points)
        scene.debugSetView(layout.picture.size, pixelHeight: layout.picture.height * 2)
        scene.stripRect = layout.strip
        scene.hostViewSize = points
        let frame = FrameData()

        func shoot(_ name: String) {
            scene.buildFrame(frame)
            frame.picturePx = layout.picturePixels(viewSize: points, targetWidth: px.w, targetHeight: px.h)
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: renderer.outputFormat, width: px.w, height: px.h, mipmapped: false)
            d.usage = [.renderTarget, .shaderRead]
            d.storageMode = .shared
            guard let tex = device.makeTexture(descriptor: d), let cb = renderer.queue.makeCommandBuffer() else { return }
            renderer.render(frame, to: tex, commandBuffer: cb)
            cb.commit()
            cb.waitUntilCompleted()
            var bytes = [UInt8](repeating: 0, count: px.w * px.h * 4)
            tex.getBytes(&bytes, bytesPerRow: px.w * 4, from: MTLRegionMake2D(0, 0, px.w, px.h), mipmapLevel: 0)
            let cs = CGColorSpace(name: CGColorSpace.sRGB)!
            let info = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.noneSkipFirst.rawValue
            guard let ctx = CGContext(data: &bytes, width: px.w, height: px.h, bitsPerComponent: 8, bytesPerRow: px.w * 4, space: cs,
                                      bitmapInfo: info), let img = ctx.makeImage() else { return }
            let url = dir.appendingPathComponent(name + ".png")
            if let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) {
                CGImageDestinationAddImage(dest, img, nil)
                CGImageDestinationFinalize(dest)
            }
            print("wrote \(url.path)")
        }

        // The title page (Hi-Res and BBC Micro) and its F5-F7 pages
        scene.debugAdvanceTitle(2.2)
        shoot("00_title")
        scene.displayMode = .micro
        shoot("00_title_bbc")
        scene.displayMode = .modern
        scene.pressKey(5)
        shoot("07_high_scores")
        scene.pressKey(6)
        shoot("08_controls")
        scene.pressKey(7)
        shoot("09_scoring")
        scene.displayMode = .micro
        shoot("09_scoring_micro")
        scene.pressKey(7)
        scene.displayMode = .modern

        let e = scene.engine

        // Wave 1 (Classic Atari): incoming ICBMs, ABM interceptors & luminous plasma fireball
        scene.startGame()
        scene.debugPump(seconds: 2.0) // enter active .playing
        e.spawnTestEnemyICBM(origin: Vec2(210, 66), target: Vec2(304, 664), speed: 68, canSplit: true, splitY: 260)
        e.spawnTestEnemyICBM(origin: Vec2(760, 66), target: Vec2(616, 664), speed: 65)
        e.spawnTestEnemyICBM(origin: Vec2(460, 66), target: Vec2(512, 640), speed: 70)
        e.setCrosshair(logicalPos: Vec2(340, 290))
        e.fire(silo: .left)
        e.setCrosshair(logicalPos: Vec2(660, 270))
        e.fire(silo: .center)
        e.spawnTestExplosion(pos: Vec2(512, 240), maxRadius: 56)
        scene.debugPump(seconds: 0.45)
        shoot("02_wave1_classic")

        // Wave 3 (Emerald Command): MIRV action + destroyed city + multiple fireballs
        e.clearWaveSpawnsForTesting()
        e.setTestWave(3)
        e.destroyCityForTesting(index: 1)
        e.spawnTestEnemyICBM(origin: Vec2(260, 66), target: Vec2(200, 664), speed: 80)
        e.spawnTestEnemyICBM(origin: Vec2(620, 66), target: Vec2(720, 664), speed: 80)
        e.spawnTestExplosion(pos: Vec2(410, 220), maxRadius: 58)
        e.spawnTestExplosion(pos: Vec2(760, 310), maxRadius: 52)
        e.setCrosshair(logicalPos: Vec2(310, 310))
        e.fire(silo: .center)
        scene.debugPump(seconds: 0.35)
        shoot("03_wave3_emerald")

        // Wave 6 (Crimson Horizon): Smart Bombs evading plasma explosions
        e.setTestWave(6)
        e.spawnTestSmartBomb(origin: Vec2(500, 140), target: Vec2(408, 664), speed: 95)
        e.spawnTestSmartBomb(origin: Vec2(780, 120), target: Vec2(824, 664), speed: 95)
        e.spawnTestExplosion(pos: Vec2(515, 255), maxRadius: 54)
        e.setCrosshair(logicalPos: Vec2(500, 210))
        e.fire(silo: .right)
        scene.debugPump(seconds: 0.35)
        shoot("04_wave6_crimson")

        // Wave clear bonus tally (clean Wave 3 clear with 5 surviving cities & remaining ABMs)
        scene.startGame()
        for _ in 0..<60 {
            scene.debugPump(seconds: 0.05)
            if case .playing = e.phase { break }
        }
        e.setTestWave(3)
        e.destroyCityForTesting(index: 1)
        e.clearWaveSpawnsForTesting()
        for m in e.enemyMissiles {
            e.spawnTestExplosion(pos: m.pos, maxRadius: 80)
        }
        for _ in 0..<120 {
            scene.debugPump(seconds: 0.1)
            if case let .bonusTally(st) = e.phase, st.citiesCounted >= 4 { break }
        }
        shoot("05_bonus_tally")

        // Back to an active wave 6 for the BBC Micro, pause and initials snapshots
        scene.startGame()
        scene.debugPump(seconds: 2.0)
        e.setTestWave(6)
        e.spawnTestEnemyICBM(origin: Vec2(240, 66), target: Vec2(304, 664), speed: 75)
        e.spawnTestSmartBomb(origin: Vec2(640, 150), target: Vec2(616, 664), speed: 90)
        e.spawnTestExplosion(pos: Vec2(470, 260), maxRadius: 56)
        e.setCrosshair(logicalPos: Vec2(560, 240))
        e.fire(silo: .left)
        scene.debugPump(seconds: 0.3)

        scene.displayMode = .micro
        shoot("11_micro")
        scene.displayMode = .modern
        scene.debugPause()
        shoot("12_pause")

        // F11 with a score that makes the table: on to the initials
        e.addPointsForTesting(30_000)
        scene.debugAbandon()
        shoot("13_initials")
    }
}
