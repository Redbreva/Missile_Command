import AppKit
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

/// Renders the 1024px app icon directly from Art.swift (`MissileCommandApp --icon <file.png>`).
enum IconRenderer {
    static func write(to path: String) {
        let size = 1024
        let cs = CGColorSpace(name: CGColorSpace.sRGB)!
        guard let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: cs,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
        let S = CGFloat(size)
        let inset: CGFloat = 100
        let tile = CGRect(x: inset, y: inset, width: S - inset * 2, height: S - inset * 2)
        let shape = CGPath(roundedRect: tile, cornerWidth: 185, cornerHeight: 185, transform: nil)

        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 30, color: Art.rgb(0, 0, 0, 0.55))
        ctx.addPath(shape)
        ctx.setFillColor(Art.rgb(0.02, 0.04, 0.10))
        ctx.fillPath()
        ctx.restoreGState()

        ctx.saveGState()
        ctx.addPath(shape)
        ctx.clip()

        // Nocturnal twilight high-altitude sky + stars + distant mountain ridge
        Art.linear(ctx, shape, [Art.rgb(0.02, 0.04, 0.14), Art.rgb(0.06, 0.08, 0.22), Art.rgb(0.14, 0.08, 0.16)],
                   CGPoint(x: 0, y: S - inset), CGPoint(x: 0, y: inset), locations: [0, 0.55, 1])

        var rng = SplitMix(seed: 1980)
        for _ in 0..<50 {
            let x = inset + CGFloat(rng.unit()) * tile.width
            let y = inset + 260 + CGFloat(rng.unit()) * (tile.height - 260)
            Art.radial(ctx, [Art.rgb(0.85, 0.94, 1.0, 0.85), Art.rgb(0.4, 0.7, 1.0, 0)],
                       center: CGPoint(x: x, y: y), radius: 2 + CGFloat(rng.unit()) * 3.5)
        }

        // Mountain range silhouette
        let mtn = Art.path([(100, 100), (100, 355), (255, 440), (410, 340), (590, 425), (760, 350), (924, 415), (924, 100)])
        Art.fill(ctx, mtn, Art.rgb(0.04, 0.05, 0.11, 0.92))

        // Sculpted dark geological defense terrain & left bunker hillside
        let ground = Art.path([(100, 100), (100, 290), (245, 290), (315, 225), (710, 225), (780, 290), (924, 290), (924, 100)])
        Art.linear(ctx, ground, [Art.rgb(0.24, 0.20, 0.16), Art.rgb(0.09, 0.08, 0.07)],
                   CGPoint(x: 512, y: 290), CGPoint(x: 512, y: 100))
        let ridge = Art.path([(100, 290), (245, 290), (315, 225), (710, 225), (780, 290), (924, 290)], close: false)
        Art.stroke(ctx, ridge, Art.rgb(0.86, 0.68, 0.30, 0.78), 3.0)

        // Realistic nocturnal metropolitan skyline in valley
        ctx.saveGState()
        ctx.beginTransparencyLayer(auxiliaryInfo: nil)
        ctx.translateBy(x: 512 - 180, y: 222)
        ctx.scaleBy(x: 5.0, y: 5.0)
        Art.drawCityIntact(ctx)
        Art.drawCityWindowGlow(ctx)
        ctx.endTransparencyLayer()
        ctx.restoreGState()

        // Hardened concrete NORAD silo bunker on left ridge
        ctx.saveGState()
        ctx.translateBy(x: 118, y: 286)
        ctx.scaleBy(x: 2.3, y: 2.3)
        Art.drawSiloIntact(ctx)
        ctx.restoreGState()

        // Hypersonic ICBM reentry plasma trails from upper atmosphere
        Art.line(ctx, (220, 924), (475, 625), Art.rgb(1.0, 0.26, 0.14, 0.28), 16)
        Art.line(ctx, (220, 924), (475, 625), Art.rgb(1.0, 0.56, 0.28, 0.92), 4.5)
        Art.line(ctx, (810, 924), (605, 600), Art.rgb(1.0, 0.26, 0.14, 0.28), 16)
        Art.line(ctx, (810, 924), (605, 600), Art.rgb(1.0, 0.56, 0.28, 0.92), 4.5)

        // Supersonic ABM interceptor exhaust streak from left bunker
        Art.line(ctx, (198, 354), (528, 578), Art.rgb(0.32, 0.84, 1.0, 0.30), 14)
        Art.line(ctx, (198, 354), (528, 578), Art.rgb(0.82, 0.96, 1.0, 0.96), 4.0)

        // Billowing thermobaric intercept detonation burst
        Art.radial(ctx, [Art.rgb(1.0, 0.36, 0.12, 0.72), Art.rgb(0.92, 0.16, 0.04, 0)],
                   center: CGPoint(x: 530, y: 580), radius: 280)
        ctx.saveGState()
        ctx.translateBy(x: 530 - 185, y: 580 - 185)
        ctx.scaleBy(x: 370, y: 370)
        Art.drawFireballCore(ctx)
        ctx.restoreGState()
        Art.radial(ctx, [Art.rgb(1, 0.98, 0.88, 0.95), Art.rgb(1, 0.68, 0.22, 0.35), Art.rgb(1, 0.45, 0.1, 0)],
                   center: CGPoint(x: 530, y: 580), radius: 135, locations: [0, 0.45, 1])

        // Crisp hairline NORAD tactical reticle over intercept point
        ctx.saveGState()
        ctx.translateBy(x: 530 - 88, y: 580 - 88)
        ctx.scaleBy(x: 5.5, y: 5.5)
        Art.drawCrosshair(ctx)
        ctx.restoreGState()

        ctx.restoreGState()
        Art.stroke(ctx, shape, Art.rgb(0.45, 0.90, 1.0, 0.28), 5)

        guard let img = ctx.makeImage() else { return }
        let url = URL(fileURLWithPath: path)
        if let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) {
            CGImageDestinationAddImage(dest, img, nil)
            CGImageDestinationFinalize(dest)
        }
    }
}
