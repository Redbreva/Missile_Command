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
        add("cityIntact", 288, 192, CGSize(width: 72, height: 48), drawCityIntact)
        add("cityWindowGlow", 288, 192, CGSize(width: 72, height: 48), drawCityWindowGlow)
        add("cityRuined", 288, 168, CGSize(width: 72, height: 42), drawCityRuined)
        add("cityRuinGlow", 288, 168, CGSize(width: 72, height: 42), drawCityRuinGlow)

        // Silo Command Bunkers & ABM Stock
        add("siloIntact", 256, 144, CGSize(width: 70, height: 40), drawSiloIntact)
        add("siloRuined", 256, 144, CGSize(width: 70, height: 40), drawSiloRuined)
        add("abmStock", 48, 96, CGSize(width: 12, height: 24), drawAbmStock)

        // Air & Orbital Threats + Interceptors (drawn pointing +x)
        add("icbmHead", 96, 96, CGSize(width: 24, height: 24), drawIcbmHead)
        add("abmHead", 96, 96, CGSize(width: 24, height: 24), drawAbmHead)
        add("bomber", 256, 128, CGSize(width: 64, height: 32), drawBomber)
        add("bomberGlow", 256, 128, CGSize(width: 64, height: 32), drawBomberGlow)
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
        // Low-profile reinforced seawall / foundation plinth
        let plinth = path([(3, 0), (69, 0), (67, 4), (5, 4)])
        linear(ctx, plinth, [rgb(0.38, 0.42, 0.50), rgb(0.16, 0.18, 0.24)], CGPoint(x: 36, y: 4), CGPoint(x: 36, y: 0))

        // Background depth skyline (recessed silhouette towers in atmospheric shadow)
        let backTowers: [(x: CGFloat, w: CGFloat, h: CGFloat)] = [
            (7, 5, 19), (14, 6, 27), (23, 5, 34), (39, 6, 33), (48, 5, 25), (56, 6, 20)
        ]
        for b in backTowers {
            let p = rect(b.x, 4, b.w, b.h)
            linear(ctx, p, [rgb(0.42, 0.48, 0.58), rgb(0.18, 0.22, 0.30)],
                   CGPoint(x: b.x, y: 4 + b.h), CGPoint(x: b.x + b.w, y: 4))
        }

        // Foreground realistic skyscrapers with setback tiers, metallic glass shading, and rim light
        let towers: [(x: CGFloat, w: CGFloat, h: CGFloat, topW: CGFloat?, spire: CGFloat)] = [
            (6, 5.2, 16, nil, 0),
            (11.5, 6.2, 24, 4.0, 3),
            (18.2, 7.0, 31, 4.6, 5),
            (25.6, 5.5, 22, nil, 0),
            (31.5, 9.0, 39, 5.6, 8),
            (41.0, 6.6, 29, 4.2, 4),
            (48.0, 5.6, 21, nil, 0),
            (54.2, 6.8, 25, 4.4, 2),
            (61.4, 4.8, 15, nil, 0)
        ]
        for b in towers {
            let body = rect(b.x, 4, b.w, b.h)
            linear(ctx, body, [rgb(0.84, 0.90, 0.98), rgb(0.48, 0.56, 0.68), rgb(0.24, 0.30, 0.40)],
                   CGPoint(x: b.x, y: 4 + b.h), CGPoint(x: b.x + b.w, y: 4), locations: [0, 0.45, 1])
            // Subtle lit left facade rim & right shadow face
            line(ctx, (b.x + 0.3, 4), (b.x + 0.3, 4 + b.h), rgb(0.95, 0.98, 1.0, 0.45), 0.55)
            fill(ctx, rect(b.x + b.w * 0.65, 4, b.w * 0.35, b.h), rgb(0.08, 0.11, 0.18, 0.32))
            // Fine structural mullions
            let cols = max(1, Int(b.w / 2.2))
            for c in 1..<cols {
                let mx = b.x + CGFloat(c) * (b.w / CGFloat(cols))
                line(ctx, (mx, 5), (mx, 3 + b.h), rgb(0.10, 0.14, 0.22, 0.38), 0.35)
            }
            if let tw = b.topW {
                let tx = b.x + (b.w - tw) * 0.5
                let tier = rect(tx, 4 + b.h, tw, 3.6)
                linear(ctx, tier, [rgb(0.88, 0.94, 1.0), rgb(0.32, 0.38, 0.50)],
                       CGPoint(x: tx, y: 7.6 + b.h), CGPoint(x: tx + tw, y: 4 + b.h))
                if b.spire > 0 {
                    let sx = b.x + b.w * 0.5
                    line(ctx, (sx, 7.6 + b.h), (sx, 7.6 + b.h + b.spire), rgb(0.86, 0.92, 0.98, 0.85), 0.7)
                }
            } else if b.spire > 0 {
                let sx = b.x + b.w * 0.5
                line(ctx, (sx, 4 + b.h), (sx, 4 + b.h + b.spire), rgb(0.86, 0.92, 0.98, 0.85), 0.7)
            }
        }
    }

    static func drawCityWindowGlow(_ ctx: CGContext) {
        // Scattered realistic warm-tungsten & cool-office micro windows across building heights
        var rng = SplitMix(seed: 1983)
        let spans: [(x0: CGFloat, x1: CGFloat, yTop: CGFloat)] = [
            (7.0, 10.2, 18.5), (12.4, 16.8, 26.5), (19.2, 24.2, 33.5), (26.4, 30.2, 24.5),
            (32.5, 39.4, 41.5), (42.0, 46.6, 31.5), (49.0, 52.6, 23.5), (55.2, 60.0, 27.5), (62.2, 65.4, 17.5)
        ]
        for sp in spans {
            var wy: CGFloat = 6.5
            while wy < sp.yTop {
                var wx = sp.x0
                while wx + 1.0 <= sp.x1 {
                    if rng.unit() > 0.42 {
                        let warm = rng.unit() > 0.45
                        let col = warm ? rgb(1.0, 0.90, 0.68, 0.85) : rgb(0.82, 0.95, 1.0, 0.78)
                        fill(ctx, rect(wx, wy, 1.05, 0.9), col)
                    }
                    wx += 1.65
                }
                wy += 2.2
            }
        }
        // Aviation strobe beacons on main spires
        for pt in [CGPoint(x: 21.7, y: 40.0), CGPoint(x: 36.0, y: 47.0), CGPoint(x: 44.3, y: 37.0)] {
            radial(ctx, [rgb(1, 0.35, 0.28, 0.95), rgb(1, 0.15, 0.1, 0)], center: pt, radius: 2.0)
        }
    }

    static func drawCityRuined(_ ctx: CGContext) {
        let base = path([(3, 0), (69, 0), (63, 5), (51, 3.5), (36, 7), (22, 4), (10, 5.5)])
        linear(ctx, base, [rgb(0.24, 0.21, 0.22), rgb(0.10, 0.09, 0.11)], CGPoint(x: 36, y: 7), CGPoint(x: 36, y: 0))

        // Shattered concrete cores and fractured skyscraper frames
        let stubs: [[(CGFloat, CGFloat)]] = [
            [(9, 3), (10, 15), (13, 12), (16, 17), (18, 3)],
            [(23, 3), (24, 21), (29, 17), (33, 25), (38, 19), (41, 22), (44, 3)],
            [(49, 3), (50, 16), (54, 13), (58, 18), (61, 3)]
        ]
        for st in stubs {
            let p = path(st)
            linear(ctx, p, [rgb(0.32, 0.28, 0.30), rgb(0.12, 0.10, 0.12)], CGPoint(x: 24, y: 24), CGPoint(x: 44, y: 3))
        }
        // Exposed dark twisted rebar & steel girders
        for (a, b) in [((25, 20), (22, 26)), ((33, 24), (36, 30)), ((35, 22), (39, 27)), ((51, 15), (49, 20))] {
            line(ctx, (CGFloat(a.0), CGFloat(a.1)), (CGFloat(b.0), CGFloat(b.1)), rgb(0.28, 0.26, 0.28), 0.7)
        }
    }

    static func drawCityRuinGlow(_ ctx: CGContext) {
        for gx in [16.0 as CGFloat, 30.0, 38.0, 53.0] {
            radial(ctx, [rgb(1, 0.42, 0.12, 0.72), rgb(0.75, 0.12, 0.02, 0)], center: CGPoint(x: gx, y: 5.0), radius: 8.5)
        }
    }

    // MARK: - Silo Command Bunkers & ABM Missiles

    static func drawSiloIntact(_ ctx: CGContext) {
        // Hardened angled reinforced-concrete NORAD launch bunker integrated with hillside
        let bunker = path([(4, 2), (13, 22), (22, 28), (48, 28), (57, 22), (66, 2)])
        linear(ctx, bunker, [rgb(0.56, 0.60, 0.66), rgb(0.28, 0.31, 0.36), rgb(0.14, 0.16, 0.20)],
               CGPoint(x: 16, y: 28), CGPoint(x: 56, y: 2), locations: [0, 0.45, 1])
        // Crisp sunlit concrete top chamfer bevel
        line(ctx, (13, 22), (22, 28), rgb(0.78, 0.84, 0.90, 0.75), 0.9)
        line(ctx, (22, 28), (48, 28), rgb(0.78, 0.84, 0.90, 0.75), 0.9)

        // Concrete armor seam & recessed blast deflectors
        line(ctx, (10, 12), (60, 12), rgb(0.12, 0.14, 0.18, 0.55), 0.8)
        let bay = rect(25, 15, 20, 11, r: 1.5)
        linear(ctx, bay, [rgb(0.08, 0.10, 0.13), rgb(0.16, 0.18, 0.22)], CGPoint(x: 35, y: 26), CGPoint(x: 35, y: 15))
        // Twin sliding steel silo doors & narrow active telemetry slit
        fill(ctx, rect(26, 16, 8.5, 9), rgb(0.22, 0.25, 0.30))
        fill(ctx, rect(35.5, 16, 8.5, 9), rgb(0.22, 0.25, 0.30))
        fill(ctx, rect(30, 22.8, 10, 1.8, r: 0.7), rgb(0.40, 0.92, 1.0, 0.9))

        // Hardened concrete blast apron with subtle recessed exhaust grate
        let apron = rect(16, 2.5, 38, 4.5, r: 0.8)
        linear(ctx, apron, [rgb(0.26, 0.28, 0.32), rgb(0.14, 0.15, 0.18)], CGPoint(x: 35, y: 7), CGPoint(x: 35, y: 2.5))
        for gx in stride(from: 19.0 as CGFloat, through: 51.0, by: 3.2) {
            line(ctx, (gx, 3.0), (gx, 6.5), rgb(0.08, 0.09, 0.11), 1.0)
        }

        // Matte phased-array tracking radar mast & dish
        line(ctx, (18, 25), (14.5, 31.5), rgb(0.60, 0.64, 0.70), 1.2)
        let dish = bezier((10, 33.5), [((12.5, 29.5), (17.5, 30.2), (19, 35.0))], close: false)
        stroke(ctx, dish, rgb(0.84, 0.88, 0.94), 1.6)
        line(ctx, (14.5, 31.5), (16.2, 34.0), rgb(0.75, 0.80, 0.86), 0.7)
    }

    static func drawSiloRuined(_ ctx: CGContext) {
        let crater = path([(4, 2), (14, 15), (24, 9), (35, 12), (46, 8), (58, 15), (66, 2)])
        linear(ctx, crater, [rgb(0.28, 0.21, 0.20), rgb(0.11, 0.09, 0.10)], CGPoint(x: 35, y: 15), CGPoint(x: 35, y: 2))
        line(ctx, (25, 10), (22, 19), rgb(0.32, 0.28, 0.28), 0.9)
        line(ctx, (46, 9), (50, 18), rgb(0.32, 0.28, 0.28), 0.9)
        radial(ctx, [rgb(1, 0.36, 0.10, 0.65), rgb(0.65, 0.08, 0.02, 0)], center: CGPoint(x: 35, y: 6.5), radius: 11)
    }

    static func drawAbmStock(_ ctx: CGContext) {
        // Realistic Sprint/Patriot tactical interceptor rocket
        let fins = path([(2.4, 2), (5.5, 8.5), (6.5, 8.5), (9.6, 2), (7.6, 2), (6.0, 4.2), (4.4, 2)])
        linear(ctx, fins, [rgb(0.46, 0.50, 0.56), rgb(0.22, 0.24, 0.28)], CGPoint(x: 2.4, y: 5), CGPoint(x: 9.6, y: 5))
        let body = path([(4.3, 2.5), (4.3, 16.5), (6.0, 22.5), (7.7, 16.5), (7.7, 2.5)])
        linear(ctx, body, [rgb(0.96, 0.97, 0.99), rgb(0.66, 0.70, 0.76), rgb(0.38, 0.42, 0.48)],
               CGPoint(x: 4.3, y: 12), CGPoint(x: 7.7, y: 12), locations: [0, 0.55, 1])
        // Dark composite nose radome & subtle tactical identification collar
        fill(ctx, path([(4.4, 17.2), (6.0, 22.5), (7.6, 17.2)]), rgb(0.76, 0.20, 0.16))
        fill(ctx, rect(4.3, 12.0, 3.4, 1.4), rgb(0.22, 0.25, 0.30))
    }

    // MARK: - Airborne Warheads, Bombers, Satellites & Smart Bombs

    static func drawIcbmHead(_ ctx: CGContext) {
        // Hypersonic dark titanium reentry vehicle inside incandescent bow shock (+x)
        radial(ctx, [rgb(1, 0.94, 0.65, 0.92), rgb(1, 0.36, 0.08, 0.35), rgb(1, 0.18, 0.04, 0)],
               center: CGPoint(x: 15, y: 12), radius: 10.5, locations: [0, 0.45, 1])
        let cone = path([(6, 9), (15, 9.6), (22, 12), (15, 14.4), (6, 15), (8, 12)])
        linear(ctx, cone, [rgb(0.98, 0.92, 0.78), rgb(0.55, 0.30, 0.24), rgb(0.22, 0.14, 0.16)],
               CGPoint(x: 22, y: 12), CGPoint(x: 6, y: 12))
        radial(ctx, [rgb(1, 1, 0.95, 1), rgb(1, 0.75, 0.3, 0)], center: CGPoint(x: 20.5, y: 12), radius: 3.5)
    }

    static func drawAbmHead(_ ctx: CGContext) {
        radial(ctx, [rgb(0.65, 0.96, 1.0, 0.92), rgb(0.25, 0.60, 1.0, 0)], center: CGPoint(x: 13, y: 12), radius: 9)
        let dart = path([(4, 9.2), (12, 10.2), (22, 12), (12, 13.8), (4, 14.8), (6.5, 12)])
        linear(ctx, dart, [rgb(1, 1, 1), rgb(0.52, 0.88, 1.0)], CGPoint(x: 22, y: 12), CGPoint(x: 4, y: 12))
    }

    static func drawBomber(_ ctx: CGContext) {
        // Realistic swept stealth flying-wing strategic bomber facing +x (64x32)
        let wing = path([
            (7, 3.5), (27, 10.5), (56, 14.8), (60, 16.0), (56, 17.2),
            (27, 21.5), (7, 28.5), (16, 19.0), (11, 16.0), (16, 13.0)
        ])
        linear(ctx, wing, [rgb(0.42, 0.46, 0.54), rgb(0.22, 0.25, 0.31), rgb(0.11, 0.13, 0.17)],
               CGPoint(x: 34, y: 28), CGPoint(x: 28, y: 4), locations: [0, 0.5, 1])
        // Subtle radar-absorbent panel highlight along swept leading edge
        line(ctx, (7, 3.5), (59, 15.8), rgb(0.65, 0.72, 0.82, 0.5), 0.75)
        line(ctx, (7, 28.5), (59, 16.2), rgb(0.65, 0.72, 0.82, 0.5), 0.75)

        // Central blended fuselage & dark flush cockpit canopy
        let spine = path([(14, 13.6), (49, 14.4), (56, 16.0), (49, 17.6), (14, 18.4)])
        linear(ctx, spine, [rgb(0.52, 0.56, 0.64), rgb(0.24, 0.27, 0.34)], CGPoint(x: 34, y: 18.4), CGPoint(x: 34, y: 13.6))
        let canopy = path([(40, 14.9), (49, 15.4), (49, 16.6), (40, 17.1)])
        linear(ctx, canopy, [rgb(0.24, 0.36, 0.46), rgb(0.08, 0.11, 0.16)], CGPoint(x: 42, y: 17), CGPoint(x: 47, y: 15))

        // Recessed twin low-observable jet exhaust slots
        for py in [10.4 as CGFloat, 19.6] {
            fill(ctx, rect(17, py, 11, 2.0, r: 0.7), rgb(0.14, 0.15, 0.19))
            fill(ctx, circle(16.5, py + 1.0, 1.2), rgb(1.0, 0.56, 0.22, 0.9))
        }
    }

    static func drawBomberGlow(_ ctx: CGContext) {
        radial(ctx, [rgb(1, 0.56, 0.18, 0.85), rgb(1, 0.2, 0.04, 0)], center: CGPoint(x: 14.5, y: 11.4), radius: 5.5)
        radial(ctx, [rgb(1, 0.56, 0.18, 0.85), rgb(1, 0.2, 0.04, 0)], center: CGPoint(x: 14.5, y: 20.6), radius: 5.5)
        radial(ctx, [rgb(1, 0.25, 0.22, 0.75), rgb(1, 0, 0, 0)], center: CGPoint(x: 8, y: 4.5), radius: 4.0)
        radial(ctx, [rgb(1, 0.25, 0.22, 0.75), rgb(1, 0, 0, 0)], center: CGPoint(x: 8, y: 27.5), radius: 4.0)
    }

    static func drawSatellite(_ ctx: CGContext) {
        // Photovoltaic solar arrays with metallic cell grid (48x48)
        for sx in [2.5 as CGFloat, 33.5] {
            let panel = rect(sx, 16, 12, 16, r: 1.0)
            linear(ctx, panel, [rgb(0.22, 0.48, 0.82), rgb(0.08, 0.18, 0.42)], CGPoint(x: sx, y: 32), CGPoint(x: sx + 12, y: 16))
            for gy in [19.2 as CGFloat, 22.4, 25.6, 28.8] { line(ctx, (sx + 0.6, gy), (sx + 11.4, gy), rgb(0.65, 0.82, 0.98, 0.45), 0.45) }
            for gx in [sx + 4, sx + 8] { line(ctx, (gx, 16.5), (gx, 31.5), rgb(0.65, 0.82, 0.98, 0.45), 0.45) }
        }
        // Aluminum truss boom
        line(ctx, (14.5, 24), (33.5, 24), rgb(0.68, 0.72, 0.78), 1.8)

        // Gold Kapton thermal MLI spacecraft bus + gimbaled optical sensor & mast
        let bus = path([(19, 16), (29, 16), (32, 21), (32, 29), (29, 34), (19, 34), (16, 29), (16, 21)])
        linear(ctx, bus, [rgb(0.96, 0.78, 0.30), rgb(0.64, 0.38, 0.10), rgb(0.38, 0.22, 0.06)],
               CGPoint(x: 17, y: 34), CGPoint(x: 31, y: 16), locations: [0, 0.55, 1])
        fill(ctx, circle(24, 25, 4.0), rgb(0.12, 0.14, 0.18))
        radial(ctx, [rgb(1.0, 0.32, 0.24), rgb(0.45, 0.08, 0.08)], center: CGPoint(x: 24, y: 25), radius: 2.3, clip: circle(24, 25, 2.3))
        line(ctx, (24, 16), (24, 8), rgb(0.76, 0.80, 0.86), 1.2)
        fill(ctx, circle(24, 7.6, 1.5), rgb(1, 0.38, 0.25))
    }

    static func drawSatelliteGlow(_ ctx: CGContext) {
        radial(ctx, [rgb(1, 0.30, 0.22, 0.9), rgb(1, 0.08, 0.04, 0)], center: CGPoint(x: 24, y: 25), radius: 8.5)
        radial(ctx, [rgb(1, 0.38, 0.22, 0.85), rgb(1, 0.1, 0.04, 0)], center: CGPoint(x: 24, y: 7.6), radius: 5.5)
    }

    static func drawSmartBomb(_ ctx: CGContext) {
        // Realistic cruciform MaRV maneuvering kill vehicle (32x32)
        for ang in [CGFloat.pi * 0.25, CGFloat.pi * 0.75, CGFloat.pi * 1.25, CGFloat.pi * 1.75] {
            let cs = cos(ang), sn = sin(ang)
            let p = path([
                (16 + cs * 4 - sn * 1.8, 16 + sn * 4 + cs * 1.8),
                (16 + cs * 14.5 - sn * 0.8, 16 + sn * 14.5 + cs * 0.8),
                (16 + cs * 14.5 + sn * 0.8, 16 + sn * 14.5 - cs * 0.8),
                (16 + cs * 4 + sn * 1.8, 16 + sn * 4 - cs * 1.8)
            ])
            linear(ctx, p, [rgb(0.68, 0.72, 0.78), rgb(0.24, 0.26, 0.32)],
                   CGPoint(x: 16 + cs * 4, y: 16 + sn * 4), CGPoint(x: 16 + cs * 14, y: 16 + sn * 14))
        }
        let body = circle(16, 16, 6.2)
        linear(ctx, body, [rgb(0.84, 0.88, 0.94), rgb(0.32, 0.35, 0.42), rgb(0.14, 0.16, 0.20)],
               CGPoint(x: 12, y: 22), CGPoint(x: 20, y: 10))
        // Glowing infrared seeker lens
        radial(ctx, [rgb(1.0, 0.92, 0.65), rgb(1.0, 0.24, 0.55), rgb(0.35, 0.05, 0.20)],
               center: CGPoint(x: 16, y: 16), radius: 3.4, clip: circle(16, 16, 3.4))
    }

    static func drawSmartBombGlow(_ ctx: CGContext) {
        radial(ctx, [rgb(1, 0.40, 0.82, 0.9), rgb(0.85, 0.12, 0.65, 0)], center: CGPoint(x: 16, y: 16), radius: 14)
    }

    // MARK: - Volumetric Plasma Explosion Core & Tactical Reticles

    static func drawFireballCore(_ ctx: CGContext) {
        // Turbulent multi-plume thermobaric fireball cloud
        radial(ctx, [rgb(1, 1, 1, 0.92), rgb(1, 1, 1, 0.48), rgb(1, 1, 1, 0)],
               center: CGPoint(x: 0.5, y: 0.5), radius: 0.44, locations: [0, 0.40, 1])
        var rng = SplitMix(seed: 1982)
        for _ in 0..<22 {
            let a = CGFloat(rng.unit()) * 2 * .pi
            let d = 0.06 + CGFloat(rng.unit()) * 0.28
            let rad = 0.12 + CGFloat(rng.unit()) * 0.16
            let alpha = 0.32 + CGFloat(rng.unit()) * 0.40
            radial(ctx, [rgb(1, 1, 1, alpha), rgb(1, 1, 1, 0)],
                   center: CGPoint(x: 0.5 + cos(a) * d, y: 0.5 + sin(a) * d), radius: rad)
        }
    }

    static func drawCrosshair(_ ctx: CGContext) {
        let c = rgb(0.98, 0.99, 1.0, 0.92)
        for sx in [-1.0 as CGFloat, 1.0] {
            for sy in [-1.0 as CGFloat, 1.0] {
                let b = path([(16 + sx * 12.5, 16 + sy * 6.5), (16 + sx * 12.5, 16 + sy * 12.5), (16 + sx * 6.5, 16 + sy * 12.5)], close: false)
                stroke(ctx, b, c, 1.2)
            }
        }
        for a in [0 as CGFloat, .pi / 2, .pi, 3 * .pi / 2] {
            line(ctx, (16 + cos(a) * 3.5, 16 + sin(a) * 3.5), (16 + cos(a) * 8.5, 16 + sin(a) * 8.5), c, 1.1)
        }
        fill(ctx, circle(16, 16, 1.4), rgb(1, 0.88, 0.38))
    }

    static func drawTargetMark(_ ctx: CGContext) {
        let c = rgb(0.45, 0.96, 1.0, 0.95)
        line(ctx, (3, 3), (13, 13), c, 1.2)
        line(ctx, (3, 13), (13, 3), c, 1.2)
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
        for _ in 0..<10 {
            let x = 0.32 + CGFloat(r.unit()) * 0.36, y = 0.32 + CGFloat(r.unit()) * 0.36
            let rad = 0.18 + CGFloat(r.unit()) * 0.20
            radial(ctx, [rgb(1, 1, 1, 0.18), rgb(1, 1, 1, 0)], center: CGPoint(x: x, y: y), radius: rad)
        }
    }

    static func drawRing(_ ctx: CGContext) {
        let r: CGFloat = 0.44
        stroke(ctx, circle(0.5, 0.5, r), rgb(1, 1, 1, 0.65), 0.032)
        stroke(ctx, circle(0.5, 0.5, r), rgb(1, 1, 1, 0.18), 0.085)
    }

    static func drawFlare(_ ctx: CGContext) {
        radial(ctx, [rgb(1, 1, 1, 1), rgb(1, 1, 1, 0)], center: CGPoint(x: 0.5, y: 0.5), radius: 0.45)
        line(ctx, (0.04, 0.5), (0.96, 0.5), rgb(1, 1, 1, 0.85), 0.025)
        line(ctx, (0.5, 0.14), (0.5, 0.86), rgb(1, 1, 1, 0.85), 0.02)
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
        linear(ctx, p, [rgb(0.56, 0.62, 0.72), rgb(0.20, 0.24, 0.30)], CGPoint(x: 4, y: 16), CGPoint(x: 16, y: 4))
    }

    static func drawVignetteBar(_ ctx: CGContext) {
        linear(ctx, rect(0, 0, 64, 16),
               [rgb(1, 1, 1, 0), rgb(1, 1, 1, 1), rgb(1, 1, 1, 1), rgb(1, 1, 1, 0)],
               CGPoint(x: 0, y: 8), CGPoint(x: 64, y: 8), locations: [0, 0.2, 0.8, 1])
    }

    static func drawReticle(_ ctx: CGContext) {
        let c = rgb(0.4, 0.96, 1.0, 0.9)
        stroke(ctx, circle(16, 16, 9), c, 1.2)
        for a in [0 as CGFloat, .pi / 2, .pi, 3 * .pi / 2] {
            line(ctx, (16 + cos(a) * 11, 16 + sin(a) * 11), (16 + cos(a) * 15, 16 + sin(a) * 15), c, 1.3)
        }
        fill(ctx, circle(16, 16, 1.5), rgb(1, 1, 1))
    }

    // MARK: - Title Logo

    static func drawLogo(_ ctx: CGContext) {
        // Sleek brushed-titanium & amber-trimmed strategic command horizon bar
        let beam = rect(80, 44, 1040, 10, r: 2)
        linear(ctx, beam, [rgb(0.32, 0.62, 0.86, 0.2), rgb(0.45, 0.84, 1.0, 0.9), rgb(0.96, 0.68, 0.22, 0.9), rgb(0.32, 0.62, 0.86, 0.2)],
               CGPoint(x: 80, y: 49), CGPoint(x: 1120, y: 49), locations: [0, 0.3, 0.7, 1])

        let font = CTFontCreateWithName("AvenirNextCondensed-Heavy" as CFString, 132, nil)
        let attr = NSAttributedString(string: "MISSILE COMMAND", attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTKernAttributeName as String): 7
        ])
        let ctLine = CTLineCreateWithAttributedString(attr)
        let w = CTLineGetTypographicBounds(ctLine, nil, nil, nil)
        let origin = CGPoint(x: (1200 - CGFloat(w)) / 2 + 2, y: 92)

        ctx.saveGState()
        ctx.textMatrix = .identity
        ctx.setLineJoin(.round)
        ctx.setTextDrawingMode(.stroke)
        ctx.setLineWidth(14)
        ctx.setStrokeColor(rgb(0.18, 0.56, 0.90, 0.22))
        ctx.textPosition = origin
        CTLineDraw(ctLine, ctx)
        ctx.setLineWidth(4)
        ctx.setStrokeColor(rgb(0.03, 0.04, 0.06, 0.85))
        ctx.textPosition = origin
        CTLineDraw(ctLine, ctx)
        ctx.restoreGState()

        ctx.saveGState()
        ctx.textMatrix = .identity
        ctx.setTextDrawingMode(.clip)
        ctx.textPosition = origin
        CTLineDraw(ctLine, ctx)
        let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                           colors: [rgb(0.96, 0.98, 1.0), rgb(0.74, 0.82, 0.92), rgb(0.40, 0.46, 0.56), rgb(0.76, 0.82, 0.90)] as CFArray,
                           locations: [0, 0.42, 0.56, 1])!
        ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: 235), end: CGPoint(x: 0, y: 92), options: [])
        ctx.restoreGState()

        ctx.saveGState()
        ctx.textMatrix = .identity
        ctx.setTextDrawingMode(.stroke)
        ctx.setLineWidth(1.4)
        ctx.setStrokeColor(rgb(0.95, 0.98, 1.0, 0.65))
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
