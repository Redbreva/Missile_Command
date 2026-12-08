import Foundation
import simd

struct Particle {
    var p: SIMD2<Float>
    var v: SIMD2<Float>
    var life: Float
    var maxLife: Float
    var size0: Float
    var size1: Float
    var c0: RGBA
    var c1: RGBA
    var sprite: Int
    var rot: Float = 0
    var spin: Float = 0
    var drag: Float = 0
    var gravity: Float = 0
    var stretch: Float = 0
}

struct FlashLight {
    var p: SIMD2<Float>
    var color: RGBA
    var intensity: Float
    var radius: Float
    var life: Float
    var maxLife: Float
}

/// Visual-only particles, dynamic lights, shake, and screen flash.
final class Effects {
    static let spriteNames = ["dot", "spark", "smoke", "ring", "flare", "debris0", "debris1", "debris2", "debris3", "bolt"]
    enum S { static let dot = 0, spark = 1, smoke = 2, ring = 3, flare = 4, debris = 5, bolt = 9 }

    var particles: [Particle] = []
    var lights: [FlashLight] = []
    var shake: Float = 0
    var screenFlash = RGBA(0, 0, 0, 0)
    private var rng = SplitMix(seed: 1980)

    init() { particles.reserveCapacity(6000) }

    func reset() {
        particles.removeAll(keepingCapacity: true)
        lights.removeAll()
        shake = 0
        screenFlash = .zero
    }

    func r(_ lo: Float, _ hi: Float) -> Float { lo + (hi - lo) * Float(rng.unit()) }

    func add(_ p: Particle) {
        if particles.count < 6000 { particles.append(p) }
    }

    func sparks(at pos: SIMD2<Float>, normal: SIMD2<Float>, count: Int, tint: RGBA, speed: Float = 220) {
        for _ in 0..<count {
            let a = atan2f(normal.y, normal.x) + r(-1.4, 1.4)
            let v = SIMD2(cosf(a), sinf(a)) * r(speed * 0.35, speed)
            let life = r(0.18, 0.50)
            add(Particle(p: pos, v: v, life: life, maxLife: life, size0: r(5, 9), size1: 2,
                         c0: glow(tint, 2.8), c1: glow(tint, 0), sprite: S.spark, drag: 1.6, gravity: 210, stretch: 1))
        }
        add(Particle(p: pos, v: .zero, life: 0.14, maxLife: 0.14, size0: 24, size1: 6, c0: glow(tint, 2.4), c1: glow(tint, 0),
                     sprite: S.dot))
    }

    func explosion(at pos: SIMD2<Float>, size: Float, tint: RGBA, debris: Int = 8, gravity: Float = 260) {
        flash(at: pos, color: tint, intensity: 3.2 * size, radius: 360 * size, life: 0.65 + 0.25 * size)
        shake = max(shake, 8 * size)

        add(Particle(p: pos, v: .zero, life: 0.24, maxLife: 0.24, size0: 84 * size, size1: 140 * size,
                     c0: glow(color(1, 0.96, 0.88), 2.8), c1: glow(tint, 0), sprite: S.flare, rot: r(0, 3)))
        add(Particle(p: pos, v: .zero, life: 0.50, maxLife: 0.50, size0: 22, size1: 200 * size,
                     c0: glow(tint, 1.9), c1: glow(tint, 0), sprite: S.ring))

        for _ in 0..<Int(20 * size) {
            let a = r(0, 6.283)
            let v = SIMD2(cosf(a), sinf(a)) * r(30, 175) * size
            let life = r(0.35, 0.85)
            add(Particle(p: pos, v: v, life: life, maxLife: life, size0: r(12, 24) * size, size1: r(30, 56) * size,
                         c0: glow(tint, 2.4), c1: glow(tint * 0.3, 0), sprite: S.dot, drag: 3))
        }

        for _ in 0..<Int(24 * size) {
            let a = r(0, 6.283)
            let v = SIMD2(cosf(a), sinf(a)) * r(110, 380) * size
            let life = r(0.30, 0.85)
            add(Particle(p: pos, v: v, life: life, maxLife: life, size0: r(7, 13), size1: 2,
                         c0: glow(color(1, 0.88, 0.45), 3), c1: glow(tint, 0), sprite: S.spark,
                         drag: 1.2, gravity: gravity, stretch: 1))
        }

        for _ in 0..<debris {
            let a = r(0.2, 2.94)
            let v = SIMD2(cosf(a), sinf(a)) * r(90, 260)
            let life = r(0.9, 1.9)
            add(Particle(p: pos, v: v, life: life, maxLife: life, size0: r(7, 12), size1: r(6, 10),
                         c0: color(1, 1, 1, 1), c1: color(0.6, 0.65, 0.75, 0), sprite: S.debris + Int(r(0, 3.99)),
                         rot: r(0, 6), spin: r(-12, 12), drag: 0.4, gravity: gravity))
        }
    }

    func smokePlume(at pos: SIMD2<Float>, dt: Float) {
        if r(0, 1) < dt * 7.5 {
            let life = r(1.2, 2.4)
            add(Particle(p: pos + SIMD2(r(-14, 14), r(2, 10)),
                         v: SIMD2(r(-10, 14), r(22, 48)),
                         life: life, maxLife: life,
                         size0: r(10, 18), size1: r(34, 54),
                         c0: color(0.28, 0.24, 0.24, 0.35), c1: color(0.1, 0.1, 0.12, 0),
                         sprite: S.smoke, rot: r(0, 6), spin: r(-0.6, 0.6), drag: 0.5))
        }
    }

    func flash(at pos: SIMD2<Float>, color c: RGBA, intensity: Float, radius: Float, life: Float) {
        lights.append(FlashLight(p: pos, color: c, intensity: intensity, radius: radius, life: life, maxLife: life))
        if lights.count > 24 { lights.removeFirst(lights.count - 24) }
    }

    func update(dt: Float) {
        shake = max(0, shake - dt * 16)
        screenFlash *= max(0, 1 - dt * 3.8)
        var i = 0
        while i < particles.count {
            var p = particles[i]
            p.life -= dt
            if p.life <= 0 {
                particles.swapAt(i, particles.count - 1)
                particles.removeLast()
                continue
            }
            p.v.y -= p.gravity * dt
            p.v *= max(0, 1 - p.drag * dt)
            p.p += p.v * dt
            p.rot += p.spin * dt
            particles[i] = p
            i += 1
        }
        lights = lights.compactMap { l in
            var l = l
            l.life -= dt
            return l.life > 0 ? l : nil
        }
    }

    func draw(into batch: inout SpriteBatch, isRetro: Bool = false) {
        for p in particles {
            let t = 1 - p.life / p.maxLife
            let size = p.size0 + (p.size1 - p.size0) * t
            let c = lerp(p.c0, p.c1, t)
            if isRetro {
                if p.sprite == S.smoke || p.sprite == S.flare || p.sprite == S.ring || p.sprite == S.dot { continue }
                let px = max(3, min(7, size * 0.55))
                let retroCol = RGBA(min(1, c.x), min(1, c.y), min(1, c.z), 1)
                batch.sprite("white", x: p.p.x, y: p.p.y, w: px, h: px, color: retroCol)
                continue
            }
            let name = Effects.spriteNames[p.sprite]
            if p.stretch > 0 {
                let speed = simd_length(p.v)
                let len = max(size, speed * 0.032 * p.stretch + size)
                batch.sprite(name, x: p.p.x, y: p.p.y, w: len, h: max(2, size * 0.45), rotation: atan2f(p.v.y, p.v.x), color: c)
            } else {
                batch.sprite(name, x: p.p.x, y: p.p.y, w: size, h: size, rotation: p.rot, color: c)
            }
        }
    }
}
