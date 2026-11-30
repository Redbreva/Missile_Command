import AppKit
import CoreGraphics
import Foundation

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: swift generate_icon.swift <output-png-path>\n", stderr)
    exit(1)
}

let outputPath = CommandLine.arguments[1]
let size = 1024
let width = size
let height = size

let colorSpace = CGColorSpaceCreateDeviceRGB()
guard let ctx = CGContext(
    data: nil,
    width: width,
    height: height,
    bitsPerComponent: 8,
    bytesPerRow: width * 4,
    space: colorSpace,
    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
) else {
    fputs("Failed to create CGContext\n", stderr)
    exit(1)
}

func rgba(_ hex: UInt32, _ alpha: CGFloat = 1.0) -> CGColor {
    let r = CGFloat((hex >> 16) & 0xFF) / 255.0
    let g = CGFloat((hex >> 8) & 0xFF) / 255.0
    let b = CGFloat(hex & 0xFF) / 255.0
    return CGColor(colorSpace: colorSpace, components: [r, g, b, alpha])!
}

// Clip to macOS rounded-squircle icon silhouette
let iconRect = CGRect(x: 24, y: 24, width: 976, height: 976)
let cornerRadius: CGFloat = 220
let clipPath = CGPath(roundedRect: iconRect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)
ctx.addPath(clipPath)
ctx.clip()

// 1. Deep night sky gradient
let skyColors = [rgba(0x020410), rgba(0x07102B)] as CFArray
if let skyGrad = CGGradient(colorsSpace: colorSpace, colors: skyColors, locations: [0.0, 1.0]) {
    ctx.drawLinearGradient(skyGrad, start: CGPoint(x: 512, y: 1024), end: CGPoint(x: 512, y: 0), options: [])
}

// Subtle stars
ctx.setFillColor(rgba(0xC9DCFF, 0.7))
let starPoints: [(CGFloat, CGFloat, CGFloat)] = [
    (160, 820, 4), (290, 900, 3), (440, 860, 4), (710, 880, 3), (860, 790, 4),
    (190, 620, 3), (820, 610, 3), (620, 740, 3.5), (340, 690, 3)
]
for s in starPoints {
    ctx.fillEllipse(in: CGRect(x: s.0, y: s.1, width: s.2, height: s.2))
}

// 2. Golden Atari terraced mountain ground (bottom)
ctx.beginPath()
ctx.move(to: CGPoint(x: 0, y: 0))
ctx.addLine(to: CGPoint(x: 0, y: 245))
ctx.addLine(to: CGPoint(x: 110, y: 295))
ctx.addLine(to: CGPoint(x: 220, y: 295))
ctx.addLine(to: CGPoint(x: 280, y: 215))
ctx.addLine(to: CGPoint(x: 740, y: 215))
ctx.addLine(to: CGPoint(x: 800, y: 295))
ctx.addLine(to: CGPoint(x: 910, y: 295))
ctx.addLine(to: CGPoint(x: 1024, y: 245))
ctx.addLine(to: CGPoint(x: 1024, y: 0))
ctx.closePath()
ctx.setFillColor(rgba(0xD8A800))
ctx.fillPath()

// Highlight ridge line
ctx.beginPath()
ctx.move(to: CGPoint(x: 0, y: 245))
ctx.addLine(to: CGPoint(x: 110, y: 295))
ctx.addLine(to: CGPoint(x: 220, y: 295))
ctx.addLine(to: CGPoint(x: 280, y: 215))
ctx.addLine(to: CGPoint(x: 740, y: 215))
ctx.addLine(to: CGPoint(x: 800, y: 295))
ctx.addLine(to: CGPoint(x: 910, y: 295))
ctx.addLine(to: CGPoint(x: 1024, y: 245))
ctx.setStrokeColor(rgba(0xFFE866))
ctx.setLineWidth(10)
ctx.strokePath()

// 3. Cyan arcade city silhouette in center valley
let cityX: CGFloat = 512
let baseY: CGFloat = 215
let towers: [(CGFloat, CGFloat, CGFloat, UInt32)] = [
    (-96, 32, 60, 0x1EEBFF),
    (-56, 36, 94, 0x246BFF),
    (-14, 42, 124, 0x1EEBFF),
    (36, 34, 84, 0x246BFF),
    (78, 28, 56, 0x1EEBFF)
]
ctx.setFillColor(rgba(0x246BFF))
ctx.fill(CGRect(x: cityX - 110, y: baseY, width: 220, height: 18))
for t in towers {
    ctx.setFillColor(rgba(t.3))
    ctx.fill(CGRect(x: cityX + t.0, y: baseY + 18, width: t.1, height: t.2))
}

// 4. Incoming crimson enemy missile trails
ctx.setLineCap(.round)
ctx.setStrokeColor(rgba(0xFF2840))
ctx.setLineWidth(12)
ctx.move(to: CGPoint(x: 210, y: 1000))
ctx.addLine(to: CGPoint(x: 520, y: 580))
ctx.strokePath()

ctx.setLineWidth(10)
ctx.move(to: CGPoint(x: 830, y: 1000))
ctx.addLine(to: CGPoint(x: 680, y: 690))
ctx.strokePath()

// Friendly blue ABM trail from left silo
ctx.setStrokeColor(rgba(0x2E86FF))
ctx.setLineWidth(12)
ctx.move(to: CGPoint(x: 165, y: 295))
ctx.addLine(to: CGPoint(x: 520, y: 580))
ctx.strokePath()

// 5. Blazing concentric Atari fireball explosion
let expCenter = CGPoint(x: 520, y: 580)
let rings: [(CGFloat, UInt32, CGFloat)] = [
    (250, 0xFF1F4B, 0.32),
    (195, 0xFF2838, 0.92),
    (145, 0xFF7A1A, 0.98),
    (96,  0xFFE638, 1.0),
    (48,  0xFFFFFF, 1.0)
]
for ring in rings {
    ctx.setFillColor(rgba(ring.1, ring.2))
    ctx.fillEllipse(in: CGRect(
        x: expCenter.x - ring.0,
        y: expCenter.y - ring.0,
        width: ring.0 * 2,
        height: ring.0 * 2
    ))
}

// 6. Crisp glowing crosshair around explosion center
ctx.setStrokeColor(rgba(0xFFFFFF, 0.95))
ctx.setLineWidth(10)
let gap: CGFloat = 34
let arm: CGFloat = 95
ctx.move(to: CGPoint(x: expCenter.x - arm, y: expCenter.y))
ctx.addLine(to: CGPoint(x: expCenter.x - gap, y: expCenter.y))
ctx.move(to: CGPoint(x: expCenter.x + gap, y: expCenter.y))
ctx.addLine(to: CGPoint(x: expCenter.x + arm, y: expCenter.y))
ctx.move(to: CGPoint(x: expCenter.x, y: expCenter.y - arm))
ctx.addLine(to: CGPoint(x: expCenter.x, y: expCenter.y - gap))
ctx.move(to: CGPoint(x: expCenter.x, y: expCenter.y + gap))
ctx.addLine(to: CGPoint(x: expCenter.x, y: expCenter.y + arm))
ctx.strokePath()

// Subtle outer glass rim
ctx.resetClip()
ctx.addPath(clipPath)
ctx.setStrokeColor(rgba(0x6CEBFF, 0.45))
ctx.setLineWidth(8)
ctx.strokePath()

guard let cgImage = ctx.makeImage() else {
    fputs("Failed to make CGImage\n", stderr)
    exit(1)
}
let rep = NSBitmapImageRep(cgImage: cgImage)
guard let pngData = rep.representation(using: .png, properties: [:]) else {
    fputs("Failed to encode PNG\n", stderr)
    exit(1)
}

let outURL = URL(fileURLWithPath: outputPath)
try FileManager.default.createDirectory(at: outURL.deletingLastPathComponent(), withIntermediateDirectories: true)
try pngData.write(to: outURL)
print("Generated icon at \(outputPath)")
