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

        // Sculpted NORAD defense ground contour + side bunker mound
        let ground = Art.path([(100, 100), (100, 290), (245, 290), (315, 225), (710, 225), (780, 290), (924, 290), (924, 100)])
        Art.linear(ctx, ground, [Art.rgb(0.86, 0.65, 0.06), Art.rgb(0.38, 0.24, 0.04)],
                   CGPoint(x: 512, y: 290), CGPoint(x: 512, y: 100))
        let ridge = Art.path([(100, 290), (245, 290), (315, 225), (710, 225), (780, 290), (924, 290)], close: false)
        Art.stroke(ctx, ridge, Art.rgb(1.0, 0.88, 0.35), 4.5)

        // Illustrated Futuristic Metropolis City in valley below
        ctx.saveGState()
        ctx.beginTransparencyLayer(auxiliaryInfo: nil)
        ctx.translateBy(x: 512 - 180, y: 222)
        ctx.scaleBy(x: 5.0, y: 5.0)
        Art.drawCityIntact(ctx)
        Art.drawCityWindowGlow(ctx)
        ctx.endTransparencyLayer()
        ctx.restoreGState()

        // Reinforced Command Bunker on left mound
        ctx.saveGState()
        ctx.translateBy(x: 118, y: 286)
        ctx.scaleBy(x: 2.3, y: 2.3)
        Art.drawSiloIntact(ctx)
        ctx.restoreGState()

        // Glowing ICBM enemy reentry trails from upper sky
        Art.line(ctx, (220, 924), (475, 625), Art.rgb(1.0, 0.24, 0.22, 0.85), 7)
        Art.line(ctx, (810, 924), (605, 600), Art.rgb(1.0, 0.24, 0.22, 0.85), 7)

        // Supersonic ABM interceptor streak from left bunker into intercept core
        Art.line(ctx, (198, 354), (528, 578), Art.rgb(0.28, 0.84, 1.0, 0.95), 7)

        // Volumetric HDR plasma fireball intercept burst (NO flat concentric circles!)
        Art.radial(ctx, [Art.rgb(1.0, 0.32, 0.14, 0.80), Art.rgb(1.0, 0.18, 0.06, 0)],
                   center: CGPoint(x: 530, y: 580), radius: 270)
        ctx.saveGState()
        ctx.translateBy(x: 530 - 190, y: 580 - 190)
        ctx.scaleBy(x: 380, y: 380)
        Art.drawFireballCore(ctx)
        ctx.restoreGState()
        Art.radial(ctx, [Art.rgb(1, 0.98, 0.85, 0.95), Art.rgb(1, 0.72, 0.2, 0)],
                   center: CGPoint(x: 530, y: 580), radius: 130)

        // Tactical reticle centered over interception
        ctx.saveGState()
        ctx.translateBy(x: 530 - 96, y: 580 - 96)
        ctx.scaleBy(x: 6.0, y: 6.0)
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
