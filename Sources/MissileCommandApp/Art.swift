import AppKit
import CoreGraphics
import CoreText

/// High-resolution procedural vector art for MISSILE COMMAND.
/// Drawn in y-up design coordinates and packed smoothly into the 4K mip-mapped texture atlas.
enum Art {
    typealias Add = (_ name: String, _ w: Int, _ h: Int, _ design: CGSize?, _ draw: @escaping (CGContext) -> Void) -> Void

    // MARK: - Core Graphics Helpers

    static func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
        CGColor(srgbRed: r, green: g, blue: b, alpha: a)
    }

    static func path(_ pts: [(CGFloat, CGFloat)], close: Bool = true) -> CGPath {
        let p = CGMutablePath()
        guard let f = pts.first else { return p }
        p.move(to: CGPoint(x: f.0, y: f.1))
        for q in pts.dropFirst() { p.addLine(to: CGPoint(x: q.0, y: q.1)) }
        if close { p.closeSubpath() }
        return p
    }

    static func bezier(_ start: (CGFloat, CGFloat), _ segs: [(c1: (CGFloat, CGFloat), c2: (CGFloat, CGFloat), to: (CGFloat, CGFloat))],
                       close: Bool = true) -> CGPath {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: start.0, y: start.1))
        for s in segs {
            p.addCurve(to: CGPoint(x: s.to.0, y: s.to.1),
                       control1: CGPoint(x: s.c1.0, y: s.c1.1),
                       control2: CGPoint(x: s.c2.0, y: s.c2.1))
        }
        if close { p.closeSubpath() }
        return p
    }

    static func linear(_ ctx: CGContext, _ p: CGPath, _ colors: [CGColor], _ a: CGPoint, _ b: CGPoint, locations: [CGFloat]? = nil) {
        ctx.saveGState()
        ctx.addPath(p)
        ctx.clip()
        let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors as CFArray, locations: locations)!
        ctx.drawLinearGradient(g, start: a, end: b, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        ctx.restoreGState()
    }

    static func radial(_ ctx: CGContext, _ colors: [CGColor], center: CGPoint, radius: CGFloat, locations: [CGFloat]? = nil,
                       clip: CGPath? = nil) {
        ctx.saveGState()
        if let clip { ctx.addPath(clip); ctx.clip() }
        let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors as CFArray, locations: locations)!
        ctx.drawRadialGradient(g, startCenter: center, startRadius: 0, endCenter: center, endRadius: radius, options: [])
        ctx.restoreGState()
    }

    static func stroke(_ ctx: CGContext, _ p: CGPath, _ c: CGColor, _ w: CGFloat, cap: CGLineCap = .round) {
        ctx.saveGState()
        ctx.addPath(p)
        ctx.setStrokeColor(c)
        ctx.setLineWidth(w)
        ctx.setLineCap(cap)
        ctx.setLineJoin(.round)
        ctx.strokePath()
        ctx.restoreGState()
    }

    static func fill(_ ctx: CGContext, _ p: CGPath, _ c: CGColor) {
        ctx.saveGState()
        ctx.addPath(p)
        ctx.setFillColor(c)
        ctx.fillPath()
        ctx.restoreGState()
    }

    static func line(_ ctx: CGContext, _ a: (CGFloat, CGFloat), _ b: (CGFloat, CGFloat), _ c: CGColor, _ w: CGFloat) {
        stroke(ctx, path([a, b], close: false), c, w)
    }

    static func circle(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat) -> CGPath {
        CGPath(ellipseIn: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2), transform: nil)
    }

    static func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, r: CGFloat = 0) -> CGPath {
        r > 0 ? CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: r, cornerHeight: r, transform: nil)
              : CGPath(rect: CGRect(x: x, y: y, width: w, height: h), transform: nil)
    }

    static func hazard(_ ctx: CGContext, _ clip: CGPath, from x0: CGFloat, to x1: CGFloat, y0: CGFloat, y1: CGFloat,
                       width: CGFloat, a: CGColor, b: CGColor) {
        ctx.saveGState()
        ctx.addPath(clip)
        ctx.clip()
        ctx.setFillColor(a)
        ctx.fill(CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0))
        ctx.setFillColor(b)
        var x = x0 - (y1 - y0)
        while x < x1 {
            ctx.addPath(path([(x, y0), (x + width, y0), (x + width + (y1 - y0), y1), (x + (y1 - y0), y1)]))
            ctx.fillPath()
            x += width * 2
        }
        ctx.restoreGState()
    }

    static func rivets(_ ctx: CGContext, _ pts: [(CGFloat, CGFloat)], r: CGFloat) {
        for p in pts {
            radial(ctx, [rgb(0.95, 0.96, 1.0), rgb(0.32, 0.34, 0.38)],
                   center: CGPoint(x: p.0 - r * 0.3, y: p.1 + r * 0.3), radius: r * 1.25,
                   clip: circle(p.0, p.1, r))
            stroke(ctx, circle(p.0, p.1, r), ink, max(0.35, r * 0.25))
        }
    }

    static let ink = rgb(0.05, 0.05, 0.07)

    // MARK: - Registration

    static func register(_ add: Add) {
        add("white", 8, 8, nil) { ctx in
            ctx.setFillColor(rgb(1, 1, 1)); ctx.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
        }

        // Defended Cities & Ruins
        add("cityIntact", 240, 160, CGSize(width: 72, height: 48), drawCityIntact)
        add("cityWindowGlow", 240, 160, CGSize(width: 72, height: 48), drawCityWindowGlow)
        add("cityRuined", 240, 140, CGSize(width: 72, height: 42), drawCityRuined)
        add("cityRuinGlow", 240, 140, CGSize(width: 72, height: 42), drawCityRuinGlow)

        // Silo Command Bunkers & ABM Stock
        add("siloIntact", 224, 128, CGSize(width: 70, height: 40), drawSiloIntact)
        add("siloRuined", 224, 128, CGSize(width: 70, height: 40), drawSiloRuined)
        add("abmStock", 48, 96, CGSize(width: 12, height: 24), drawAbmStock)

        // Air & Orbital Threats + Interceptors (drawn pointing +x)
        add("icbmHead", 96, 96, CGSize(width: 24, height: 24), drawIcbmHead)
        add("abmHead", 96, 96, CGSize(width: 24, height: 24), drawAbmHead)
        add("bomber", 240, 112, CGSize(width: 60, height: 28), drawBomber)
        add("bomberGlow", 240, 112, CGSize(width: 60, height: 28), drawBomberGlow)
        add("satellite", 192, 192, CGSize(width: 48, height: 48), drawSatellite)
        add("satelliteGlow", 192, 192, CGSize(width: 48, height: 48), drawSatelliteGlow)
        add("smartBomb", 128, 128, CGSize(width: 32, height: 32), drawSmartBomb)
        add("smartBombGlow", 128, 128, CGSize(width: 32, height: 32), drawSmartBombGlow)

        // Explosions & Tactical Reticles
        add("fireballCore", 256, 256, CGSize(width: 1, height: 1), drawFireballCore)
        add("crosshair", 128, 128, CGSize(width: 32, height: 32), drawCrosshair)
        add("targetMark", 64, 64, CGSize(width: 16, height: 16), drawTargetMark)

        // FX & UI
        add("dot", 128, 128, CGSize(width: 1, height: 1), drawDot)
        add("spark", 128, 32, CGSize(width: 4, height: 1), drawSpark)
        add("smoke", 128, 128, CGSize(width: 1, height: 1), drawSmoke)
        add("ring", 256, 256, CGSize(width: 1, height: 1), drawRing)
        add("flare", 256, 256, CGSize(width: 1, height: 1), drawFlare)
        for i in 0..<4 { add("debris\(i)", 64, 64, CGSize(width: 20, height: 20)) { ctx in drawDebris(ctx, seed: i) } }
        add("bolt", 128, 32, CGSize(width: 4, height: 1), drawBolt)
        add("vignetteBar", 64, 16, nil, drawVignetteBar)
        add("reticle", 64, 64, CGSize(width: 32, height: 32), drawReticle)

        // Marquee Logo
        add("logo", 1200, 280, CGSize(width: 1200, height: 280), drawLogo)
    }

    // MARK: - Defended Cities & Ruins

    static func drawCityIntact(_ ctx: CGContext) {
        // Armored cityscape foundation plinth
        let plinth = path([(4, 0), (68, 0), (65, 5), (7, 5)])
        linear(ctx, plinth, [rgb(0.65, 0.72, 0.85), rgb(0.26, 0.30, 0.42)], CGPoint(x: 36, y: 5), CGPoint(x: 36, y: 0))
        stroke(ctx, plinth, ink, 1.1)

        // Elevated transit skybridge connecting outer towers
        fill(ctx, rect(14, 14, 44, 3.0, r: 0.8), rgb(0.45, 0.56, 0.74))
        stroke(ctx, rect(14, 14, 44, 3.0, r: 0.8), ink, 0.7)

        // Tapered skyscrapers across the skyline (neutral cool-bright metallic/glass tones for palette tinting)
        let buildings: [(pts: [(CGFloat, CGFloat)], hi: CGColor, lo: CGColor)] = [
            // Far left tower
            ([(8, 5), (8, 22), (11, 25), (16, 25), (16, 5)], rgb(0.78, 0.88, 1.0), rgb(0.32, 0.42, 0.62)),
            // Mid-left stepped skyscraper
            ([(17, 5), (17, 31), (20, 34), (27, 34), (27, 5)], rgb(0.92, 0.96, 1.0), rgb(0.42, 0.52, 0.74)),
            // Tall central citadel arcology + needle spire
            ([(28, 5), (29, 36), (33, 41), (36, 41), (39, 41), (43, 36), (44, 5)], rgb(1.0, 1.0, 1.0), rgb(0.48, 0.58, 0.80)),
            // Mid-right chamfered tower
            ([(45, 5), (45, 29), (51, 33), (54, 29), (54, 5)], rgb(0.88, 0.94, 1.0), rgb(0.38, 0.48, 0.68)),
            // Far right wing tower
            ([(55, 5), (55, 21), (59, 24), (64, 21), (64, 5)], rgb(0.75, 0.85, 0.98), rgb(0.30, 0.40, 0.60))
        ]
        for b in buildings {
            let p = path(b.pts)
            linear(ctx, p, [b.hi, b.lo], CGPoint(x: 20, y: 40), CGPoint(x: 52, y: 5))
            stroke(ctx, p, ink, 1.05)
        }
        // Central communication needle spire & roof beacons
        line(ctx, (36, 41), (36, 47), rgb(0.95, 0.98, 1.0), 1.4)
        line(ctx, (23, 34), (23, 38), rgb(0.9, 0.95, 1.0), 1.0)
        // Architectural vertical mullions
        for x in [12.0 as CGFloat, 22.0, 33.5, 38.5, 49.5, 59.5] {
            line(ctx, (x, 7), (x, 22), rgb(0.12, 0.16, 0.28, 0.55), 0.7)
        }
    }

    static func drawCityWindowGlow(_ ctx: CGContext) {
        // Illuminated window strips & spire beacons (additive pass)
        let strips: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
            (10, 18, 4, 1.6), (10, 12, 4, 1.6),
            (19, 28, 6, 1.6), (19, 22, 6, 1.6), (19, 16, 6, 1.6),
            (31, 35, 10, 1.8), (31, 29, 10, 1.8), (31, 23, 10, 1.8), (31, 17, 10, 1.8),
            (47, 26, 5, 1.6), (47, 20, 5, 1.6), (57, 17, 4, 1.6)
        ]
        for s in strips {
            fill(ctx, rect(s.0, s.1, s.2, s.3), rgb(1, 0.98, 0.85, 0.9))
        }
        radial(ctx, [rgb(1, 1, 1, 1), rgb(1, 0.9, 0.7, 0)], center: CGPoint(x: 36, y: 46.5), radius: 3.5)
    }

    static func drawCityRuined(_ ctx: CGContext) {
        let base = path([(4, 0), (68, 0), (62, 6), (46, 4), (36, 8), (22, 5), (10, 6)])
        linear(ctx, base, [rgb(0.32, 0.24, 0.24), rgb(0.14, 0.10, 0.12)], CGPoint(x: 36, y: 8), CGPoint(x: 36, y: 0))
        stroke(ctx, base, ink, 1.1)

        // Shattered snapped tower stubs & exposed rebar
        let stubs: [[(CGFloat, CGFloat)]] = [
            [(10, 5), (10, 16), (14, 13), (17, 18), (18, 5)],
            [(25, 5), (27, 22), (32, 16), (36, 25), (41, 18), (44, 5)],
            [(50, 5), (51, 15), (55, 12), (59, 17), (61, 5)]
        ]
        for st in stubs {
            let p = path(st)
            linear(ctx, p, [rgb(0.45, 0.36, 0.36), rgb(0.18, 0.14, 0.16)], CGPoint(x: 36, y: 24), CGPoint(x: 36, y: 5))
            stroke(ctx, p, ink, 1.0)
        }
        // Bent steel rebar rods
        line(ctx, (27, 22), (24, 27), rgb(0.5, 0.45, 0.45), 0.9)
        line(ctx, (36, 25), (40, 30), rgb(0.5, 0.45, 0.45), 0.9)
    }

    static func drawCityRuinGlow(_ ctx: CGContext) {
        for gx in [20.0 as CGFloat, 36.0, 52.0] {
            radial(ctx, [rgb(1, 0.48, 0.12, 0.9), rgb(0.8, 0.12, 0.02, 0)], center: CGPoint(x: gx, y: 6), radius: 10)
        }
    }

    // MARK: - Silo Command Bunkers & ABM Missiles

    static func drawSiloIntact(_ ctx: CGContext) {
        let bunker = path([(4, 2), (14, 24), (24, 30), (46, 30), (56, 24), (66, 2)])
        linear(ctx, bunker, [rgb(0.72, 0.76, 0.84), rgb(0.32, 0.36, 0.44), rgb(0.18, 0.20, 0.26)],
               CGPoint(x: 20, y: 30), CGPoint(x: 50, y: 2))
        stroke(ctx, bunker, ink, 1.4)

        // Central missile launch bay recess & glowing aperture
        let bay = rect(24, 14, 22, 13, r: 2)
        fill(ctx, bay, rgb(0.10, 0.12, 0.16))
        stroke(ctx, bay, ink, 1.0)
        fill(ctx, rect(28, 22, 14, 4, r: 1.5), rgb(0.38, 0.94, 1.0))

        // Hazard blast apron along base
        let apron = rect(14, 2, 42, 6, r: 1)
        hazard(ctx, apron, from: 14, to: 56, y0: 2, y1: 8, width: 5, a: rgb(0.95, 0.72, 0.14), b: rgb(0.14, 0.14, 0.16))
        stroke(ctx, apron, ink, 0.9)

        // Side radar tracking dish on bunker roof
        line(ctx, (18, 25), (14, 32), rgb(0.75, 0.80, 0.88), 1.6)
        let dish = bezier((9, 34), [((12, 29), (18, 30), (19, 36))])
        stroke(ctx, dish, rgb(0.92, 0.96, 1.0), 2.0)

        rivets(ctx, [(20, 27), (50, 27), (10, 12), (60, 12)], r: 1.1)
    }

    static func drawSiloRuined(_ ctx: CGContext) {
        let crater = path([(4, 2), (14, 15), (24, 9), (35, 13), (46, 8), (58, 16), (66, 2)])
        linear(ctx, crater, [rgb(0.36, 0.24, 0.22), rgb(0.14, 0.10, 0.12)], CGPoint(x: 35, y: 16), CGPoint(x: 35, y: 2))
        stroke(ctx, crater, ink, 1.3)
        line(ctx, (25, 10), (22, 20), rgb(0.42, 0.36, 0.36), 1.2)
        line(ctx, (46, 9), (50, 19), rgb(0.42, 0.36, 0.36), 1.2)
        radial(ctx, [rgb(1, 0.38, 0.1, 0.8), rgb(0.7, 0.1, 0.02, 0)], center: CGPoint(x: 35, y: 7), radius: 13)
    }

    static func drawAbmStock(_ ctx: CGContext) {
        // Finned vertical ABM interceptor rocket
        let fins = path([(2, 2), (6, 9), (10, 2), (8, 2), (6, 4), (4, 2)])
        fill(ctx, fins, rgb(0.92, 0.24, 0.22))
        stroke(ctx, fins, ink, 0.8)
        let body = path([(4, 3), (4, 16), (6, 22), (8, 16), (8, 3)])
        linear(ctx, body, [rgb(1, 1, 1), rgb(0.68, 0.76, 0.88)], CGPoint(x: 4, y: 12), CGPoint(x: 8, y: 12))
        stroke(ctx, body, ink, 0.9)
        fill(ctx, path([(4, 16), (6, 22), (8, 16)]), rgb(0.95, 0.28, 0.22))
    }

    // MARK: - Airborne Warheads, Bombers, Satellites & Smart Bombs

    static func drawIcbmHead(_ ctx: CGContext) {
        // Drawn pointing +x (center 12, 12)
        radial(ctx, [rgb(1, 0.92, 0.55, 0.9), rgb(1, 0.32, 0.08, 0)], center: CGPoint(x: 15, y: 12), radius: 10)
        let body = path([(4, 8), (14, 8), (22, 12), (14, 16), (4, 16), (7, 12)])
        linear(ctx, body, [rgb(1.0, 0.94, 0.72), rgb(1.0, 0.38, 0.16), rgb(0.65, 0.10, 0.12)],
               CGPoint(x: 22, y: 12), CGPoint(x: 4, y: 12))
        stroke(ctx, body, ink, 1.1)
        fill(ctx, circle(19, 12, 2.2), rgb(1, 1, 0.92))
    }

    static func drawAbmHead(_ ctx: CGContext) {
        radial(ctx, [rgb(0.45, 0.96, 1.0, 0.95), rgb(0.2, 0.5, 1.0, 0)], center: CGPoint(x: 12, y: 12), radius: 9)
        let body = path([(3, 7), (10, 9.5), (22, 12), (10, 14.5), (3, 17), (6, 12)])
        linear(ctx, body, [rgb(1, 1, 1), rgb(0.38, 0.92, 1.0)], CGPoint(x: 22, y: 12), CGPoint(x: 3, y: 12))
        stroke(ctx, body, ink, 1.0)
    }

    static func drawBomber(_ ctx: CGContext) {
        // Swept-wing flying strategic stealth bomber facing +x (60x28)
        let wing = path([
            (6, 4), (24, 10), (54, 13.5), (57, 14.5), (54, 15.5),
            (24, 19), (6, 25), (14, 16.5), (11, 14.5), (14, 12.5)
        ])
        linear(ctx, wing, [rgb(0.75, 0.80, 0.88), rgb(0.34, 0.38, 0.48), rgb(0.18, 0.20, 0.28)],
               CGPoint(x: 32, y: 24), CGPoint(x: 32, y: 4))
        stroke(ctx, wing, ink, 1.3)

        // Fuselage spine & armored cockpit canopy
        let spine = path([(12, 12), (48, 12.8), (54, 14.5), (48, 16.2), (12, 17)])
        linear(ctx, spine, [rgb(0.92, 0.95, 1.0), rgb(0.42, 0.46, 0.56)], CGPoint(x: 32, y: 17), CGPoint(x: 32, y: 12))
        stroke(ctx, spine, ink, 0.9)
        let canopy = path([(38, 13.2), (47, 13.8), (47, 15.2), (38, 15.8)])
        fill(ctx, canopy, rgb(1.0, 0.72, 0.16))
        stroke(ctx, canopy, ink, 0.7)

        // Twin jet pods
        for py in [8.2 as CGFloat, 19.2] {
            fill(ctx, rect(16, py, 12, 2.6, r: 1), rgb(0.24, 0.26, 0.32))
            fill(ctx, circle(16, py + 1.3, 1.4), rgb(1.0, 0.52, 0.14))
        }
        rivets(ctx, [(28, 14.5), (20, 14.5)], r: 0.9)
    }

    static func drawBomberGlow(_ ctx: CGContext) {
        radial(ctx, [rgb(1, 0.55, 0.15, 0.9), rgb(1, 0.2, 0.05, 0)], center: CGPoint(x: 13, y: 9.5), radius: 6)
        radial(ctx, [rgb(1, 0.55, 0.15, 0.9), rgb(1, 0.2, 0.05, 0)], center: CGPoint(x: 13, y: 20.5), radius: 6)
        radial(ctx, [rgb(1, 0.2, 0.2, 0.9), rgb(1, 0, 0, 0)], center: CGPoint(x: 7, y: 5), radius: 5)
        radial(ctx, [rgb(1, 0.2, 0.2, 0.9), rgb(1, 0, 0, 0)], center: CGPoint(x: 7, y: 24), radius: 5)
    }

    static func drawSatellite(_ ctx: CGContext) {
        // Gridded solar panel arrays left & right (48x48)
        for sx in [3.0 as CGFloat, 33.0] {
            let panel = rect(sx, 16, 12, 16, r: 1.5)
            linear(ctx, panel, [rgb(0.28, 0.62, 0.98), rgb(0.10, 0.26, 0.58)], CGPoint(x: sx, y: 32), CGPoint(x: sx + 12, y: 16))
            stroke(ctx, panel, ink, 1.1)
            for gy in [20.0 as CGFloat, 24.0, 28.0] { line(ctx, (sx + 1, gy), (sx + 11, gy), rgb(0.75, 0.92, 1.0, 0.65), 0.7) }
            line(ctx, (sx + 6, 16), (sx + 6, 32), rgb(0.75, 0.92, 1.0, 0.65), 0.7)
        }
        line(ctx, (15, 24), (33, 24), rgb(0.82, 0.86, 0.92), 2.4)

        // Octagonal armored sensor core + dish below
        let bus = path([(19, 16), (29, 16), (32, 21), (32, 29), (29, 34), (19, 34), (16, 29), (16, 21)])
        linear(ctx, bus, [rgb(1.0, 0.88, 0.35), rgb(0.78, 0.44, 0.10)], CGPoint(x: 18, y: 34), CGPoint(x: 30, y: 16))
        stroke(ctx, bus, ink, 1.3)
        // Sensor eye + lower emitter spire
        fill(ctx, circle(24, 25, 4.2), rgb(0.14, 0.14, 0.18))
        fill(ctx, circle(24, 25, 2.3), rgb(1.0, 0.25, 0.22))
        line(ctx, (24, 16), (24, 8), rgb(0.85, 0.88, 0.94), 1.6)
        fill(ctx, circle(24, 7.5, 1.8), rgb(1, 0.4, 0.3))
    }

    static func drawSatelliteGlow(_ ctx: CGContext) {
        radial(ctx, [rgb(1, 0.32, 0.24, 0.95), rgb(1, 0.08, 0.05, 0)], center: CGPoint(x: 24, y: 25), radius: 9)
        radial(ctx, [rgb(1, 0.4, 0.25, 0.9), rgb(1, 0.1, 0.05, 0)], center: CGPoint(x: 24, y: 7.5), radius: 6)
    }

    static func drawSmartBomb(_ ctx: CGContext) {
        // Spinning razor-finned homing seeker warhead (32x32)
        let star = path([
            (16, 2), (19.5, 11), (29, 8), (21.5, 16), (29, 24), (19.5, 21),
            (16, 30), (12.5, 21), (3, 24), (10.5, 16), (3, 8), (12.5, 11)
        ])
        linear(ctx, star, [rgb(1.0, 0.82, 0.98), rgb(0.92, 0.22, 0.85), rgb(0.42, 0.06, 0.48)],
               CGPoint(x: 6, y: 28), CGPoint(x: 26, y: 4))
        stroke(ctx, star, ink, 1.3)
        fill(ctx, circle(16, 16, 4.5), rgb(1.0, 0.96, 0.72))
        stroke(ctx, circle(16, 16, 4.5), ink, 1.0)
    }

    static func drawSmartBombGlow(_ ctx: CGContext) {
        radial(ctx, [rgb(1, 0.45, 0.96, 0.95), rgb(0.85, 0.12, 0.9, 0)], center: CGPoint(x: 16, y: 16), radius: 15)
    }

    // MARK: - Volumetric Plasma Explosion Core & Tactical Reticles

    static func drawFireballCore(_ ctx: CGContext) {
        // Churning multi-lobe plasma cloud (NOT plain circles)
        radial(ctx, [rgb(1, 1, 1, 0.95), rgb(1, 1, 1, 0.55), rgb(1, 1, 1, 0)],
               center: CGPoint(x: 0.5, y: 0.5), radius: 0.48, locations: [0, 0.42, 1])
        var rng = SplitMix(seed: 31)
        for _ in 0..<12 {
            let a = CGFloat(rng.unit()) * 2 * .pi
            let d = 0.08 + CGFloat(rng.unit()) * 0.22
            let rad = 0.16 + CGFloat(rng.unit()) * 0.14
            radial(ctx, [rgb(1, 1, 1, 0.55), rgb(1, 1, 1, 0)],
                   center: CGPoint(x: 0.5 + cos(a) * d, y: 0.5 + sin(a) * d), radius: rad)
        }
    }

    static func drawCrosshair(_ ctx: CGContext) {
        let c = rgb(1, 1, 1, 0.96)
        for sx in [-1.0 as CGFloat, 1.0] {
            for sy in [-1.0 as CGFloat, 1.0] {
                let b = path([(16 + sx * 12, 16 + sy * 6), (16 + sx * 12, 16 + sy * 12), (16 + sx * 6, 16 + sy * 12)], close: false)
                stroke(ctx, b, ink, 3.0)
                stroke(ctx, b, c, 1.6)
            }
        }
        for a in [0 as CGFloat, .pi / 2, .pi, 3 * .pi / 2] {
            line(ctx, (16 + cos(a) * 4, 16 + sin(a) * 4), (16 + cos(a) * 9, 16 + sin(a) * 9), c, 1.5)
        }
        fill(ctx, circle(16, 16, 1.8), rgb(1, 0.9, 0.35))
    }

    static func drawTargetMark(_ ctx: CGContext) {
        let c = rgb(0.45, 0.96, 1.0, 0.95)
        line(ctx, (3, 3), (13, 13), ink, 3.0); line(ctx, (3, 3), (13, 13), c, 1.6)
        line(ctx, (3, 13), (13, 3), ink, 3.0); line(ctx, (3, 13), (13, 3), c, 1.6)
    }

    // MARK: - FX Sprites

    static func drawDot(_ ctx: CGContext) {
        radial(ctx, [rgb(1, 1, 1, 1), rgb(1, 1, 1, 0.55), rgb(1, 1, 1, 0)],
               center: CGPoint(x: 0.5, y: 0.5), radius: 0.5, locations: [0, 0.35, 1])
    }

    static func drawSpark(_ ctx: CGContext) {
        radial(ctx, [rgb(1, 1, 1, 1), rgb(1, 1, 1, 0)], center: CGPoint(x: 2, y: 0.5), radius: 2, clip: rect(0, 0, 4, 1, r: 0.5))
    }

    static func drawSmoke(_ ctx: CGContext) {
        var r = SplitMix(seed: 19)
        for _ in 0..<8 {
            let x = 0.35 + CGFloat(r.unit()) * 0.3, y = 0.35 + CGFloat(r.unit()) * 0.3
            let rad = 0.2 + CGFloat(r.unit()) * 0.18
            radial(ctx, [rgb(1, 1, 1, 0.18), rgb(1, 1, 1, 0)], center: CGPoint(x: x, y: y), radius: rad)
        }
    }

    static func drawRing(_ ctx: CGContext) {
        let r: CGFloat = 0.44
        stroke(ctx, circle(0.5, 0.5, r), rgb(1, 1, 1, 0.9), 0.055)
        stroke(ctx, circle(0.5, 0.5, r), rgb(1, 1, 1, 0.25), 0.12)
    }

    static func drawFlare(_ ctx: CGContext) {
        radial(ctx, [rgb(1, 1, 1, 1), rgb(1, 1, 1, 0)], center: CGPoint(x: 0.5, y: 0.5), radius: 0.45)
        line(ctx, (0.04, 0.5), (0.96, 0.5), rgb(1, 1, 1, 0.85), 0.03)
        line(ctx, (0.5, 0.14), (0.5, 0.86), rgb(1, 1, 1, 0.85), 0.025)
    }

    static func drawBolt(_ ctx: CGContext) {
        fill(ctx, rect(0, 0.2, 4, 0.6, r: 0.3), rgb(1, 1, 1, 0.95))
    }

    static func drawDebris(_ ctx: CGContext, seed: Int) {
        var r = SplitMix(seed: UInt64(seed + 67))
        var pts: [(CGFloat, CGFloat)] = []
        let n = 4 + seed % 3
        for k in 0..<n {
            let a = CGFloat(k) / CGFloat(n) * 2 * .pi + CGFloat(r.unit()) * 0.5
            let rad = 3.5 + CGFloat(r.unit()) * 5.5
            pts.append((10 + cos(a) * rad, 10 + sin(a) * rad * 0.72))
        }
        let p = path(pts)
        linear(ctx, p, [rgb(0.62, 0.72, 0.88), rgb(0.24, 0.28, 0.38)], CGPoint(x: 4, y: 16), CGPoint(x: 16, y: 4))
        stroke(ctx, p, ink, 0.9)
    }

    static func drawVignetteBar(_ ctx: CGContext) {
        linear(ctx, rect(0, 0, 64, 16),
               [rgb(1, 1, 1, 0), rgb(1, 1, 1, 1), rgb(1, 1, 1, 1), rgb(1, 1, 1, 0)],
               CGPoint(x: 0, y: 8), CGPoint(x: 64, y: 8), locations: [0, 0.2, 0.8, 1])
    }

    static func drawReticle(_ ctx: CGContext) {
        let c = rgb(0.4, 0.96, 1.0, 0.9)
        stroke(ctx, circle(16, 16, 9), c, 1.4)
        for a in [0 as CGFloat, .pi / 2, .pi, 3 * .pi / 2] {
            line(ctx, (16 + cos(a) * 11, 16 + sin(a) * 11), (16 + cos(a) * 15, 16 + sin(a) * 15), c, 1.5)
        }
        fill(ctx, circle(16, 16, 1.8), rgb(1, 1, 1))
    }

    // MARK: - Title Logo

    static func drawLogo(_ ctx: CGContext) {
        let beam = rect(50, 26, 1100, 36, r: 6)
        linear(ctx, beam, [rgb(0.22, 0.55, 0.96), rgb(0.08, 0.22, 0.52), rgb(0.04, 0.10, 0.28)],
               CGPoint(x: 50, y: 62), CGPoint(x: 50, y: 26))
        stroke(ctx, beam, rgb(0.03, 0.04, 0.06), 3.0)
        for i in 0..<11 { rivets(ctx, [(100 + CGFloat(i) * 100, 44)], r: 5.5) }

        let font = CTFontCreateWithName("AvenirNextCondensed-Heavy" as CFString, 134, nil)
        let attr = NSAttributedString(string: "MISSILE COMMAND", attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTKernAttributeName as String): 6
        ])
        let ctLine = CTLineCreateWithAttributedString(attr)
        let w = CTLineGetTypographicBounds(ctLine, nil, nil, nil)
        let origin = CGPoint(x: (1200 - CGFloat(w)) / 2 + 3, y: 92)

        ctx.saveGState()
        ctx.textMatrix = .identity
        ctx.setLineJoin(.round)
        ctx.setTextDrawingMode(.stroke)
        ctx.setLineWidth(18)
        ctx.setStrokeColor(rgb(0.22, 0.72, 1.0, 0.32))
        ctx.textPosition = origin
        CTLineDraw(ctLine, ctx)
        ctx.setLineWidth(9)
        ctx.setStrokeColor(rgb(0.04, 0.03, 0.05, 1))
        ctx.textPosition = origin
        CTLineDraw(ctLine, ctx)
        ctx.restoreGState()

        ctx.saveGState()
        ctx.textMatrix = .identity
        ctx.setTextDrawingMode(.clip)
        ctx.textPosition = origin
        CTLineDraw(ctLine, ctx)
        let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                           colors: [rgb(1, 0.98, 0.92), rgb(0.45, 0.95, 1.0), rgb(0.98, 0.78, 0.22), rgb(0.95, 0.22, 0.26), rgb(1, 0.82, 0.35)] as CFArray,
                           locations: [0, 0.28, 0.50, 0.74, 1])!
        ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: 235), end: CGPoint(x: 0, y: 92), options: [])
        ctx.setFillColor(rgb(0.03, 0.04, 0.06, 0.35))
        ctx.fill(CGRect(x: 0, y: 150, width: 1200, height: 3.5))
        ctx.restoreGState()

        ctx.saveGState()
        ctx.textMatrix = .identity
        ctx.setTextDrawingMode(.stroke)
        ctx.setLineWidth(1.8)
        ctx.setStrokeColor(rgb(1, 0.98, 0.92, 0.82))
        ctx.textPosition = origin
        CTLineDraw(ctLine, ctx)
        ctx.restoreGState()
    }
}

struct SplitMix {
    var state: UInt64
    init(seed: UInt64) { state = seed &* 0x9E37_79B9_7F4A_7C15 &+ 1 }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    mutating func unit() -> Double { Double(next() >> 11) / Double(1 << 53) }
}
