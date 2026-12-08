import AppKit
import CoreGraphics

/// Crisp 1980s 8-bit pixel sprites and 8x8 bitmap glyphs for BBC Micro and Arcade CRT modes.
enum RetroArt {
    typealias Add = (_ name: String, _ w: Int, _ h: Int, _ design: CGSize?, _ draw: @escaping (CGContext) -> Void) -> Void

    static func drawGrid(_ ctx: CGContext, rows: [String], px: Int, palette: [Character: CGColor]) {
        ctx.saveGState()
        ctx.setAllowsAntialiasing(false)
        ctx.setShouldAntialias(false)
        ctx.interpolationQuality = .none
        let h = rows.count
        for (r, row) in rows.enumerated() {
            let y = (h - 1 - r) * px
            for (c, ch) in row.enumerated() {
                guard let col = palette[ch] else { continue }
                ctx.setFillColor(col)
                ctx.fill(CGRect(x: c * px, y: y, width: px, height: px))
            }
        }
        ctx.restoreGState()
    }

    static func register(_ add: Add) {
        let W = Art.rgb(1.0, 1.0, 1.0)
        let S = Art.rgb(0.82, 0.86, 0.92)
        let Y = Art.rgb(1.0, 0.92, 0.22)
        let O = Art.rgb(1.0, 0.48, 0.10)
        let R = Art.rgb(1.0, 0.16, 0.16)
        let C = Art.rgb(0.18, 0.96, 1.0)
        let M = Art.rgb(1.0, 0.24, 0.92)
        let K = Art.rgb(0.08, 0.08, 0.10)

        // Blocky 1980 skyline (24x14 -> 96x56)
        add("retro_cityIntact", 96, 56, nil) { ctx in
            let rows = [
                "...........WW...........",
                "...........WW...........",
                ".....WW....WW....WW.....",
                ".....WW...WWWW...WW.....",
                "..WW.WWW..WWWW..WWW.....",
                "..WW.WWW.WWWWWW.WWW..WW.",
                ".WWW.WWW.WWWWWW.WWW..WW.",
                ".WWWWWWW.WWWWWW.WWWW.WW.",
                ".WWWWWWWWWWWWWWWWWWWWWW.",
                ".WWWWWWWWWWWWWWWWWWWWWW.",
                "WWWWWWWWWWWWWWWWWWWWWWWW",
                "WWWWWWWWWWWWWWWWWWWWWWWW",
                "SSSSSSSSSSSSSSSSSSSSSSSS",
                "SSSSSSSSSSSSSSSSSSSSSSSS"
            ]
            drawGrid(ctx, rows: rows, px: 4, palette: ["W": W, "S": S])
        }

        // Lit windows overlay (24x14 -> 96x56)
        add("retro_cityWindowGlow", 96, 56, nil) { ctx in
            let rows = [
                "........................",
                "........................",
                "........................",
                "..........W..W..........",
                "......W..........W......",
                ".........W....W.........",
                "..W..W..........W.......",
                ".........W....W......W..",
                "..W...W..W....W..W...W..",
                "..W...W..........W...W..",
                ".W.W..W..W....W..W..W.W.",
                "........................",
                "........................",
                "........................"
            ]
            drawGrid(ctx, rows: rows, px: 4, palette: ["W": W])
        }

        // Jagged pixel city rubble (24x10 -> 96x40)
        add("retro_cityRuined", 96, 40, nil) { ctx in
            let rows = [
                "........................",
                "........................",
                "..........Y.............",
                "....R.....O....Y........",
                "...OR....RO....OR.......",
                "..RROO..ORRO...ORR...R..",
                ".SSSSO.OSSSSO.SSSSO.SS..",
                ".SSSSSSSSSSSSSSSSSSSSSS.",
                "SSSSSSSSSSSSSSSSSSSSSSSS",
                "SSSSSSSSSSSSSSSSSSSSSSSS"
            ]
            drawGrid(ctx, rows: rows, px: 4, palette: ["Y": Y, "O": O, "R": R, "S": Art.rgb(0.45, 0.36, 0.38)])
        }

        // 8-bit Bunker Mound Crest / Silo Launcher (22x10 -> 88x40)
        add("retro_siloIntact", 88, 40, nil) { ctx in
            let rows = [
                "......................",
                "......WWWWWWWWWW......",
                ".....WWCCCCCCCCWW.....",
                "....WWWKKKKKKKKWWW....",
                "...WWWWWWYYYYWWWWWW...",
                "..WWWWWWWWWWWWWWWWWW..",
                ".SSSSSSSSSSSSSSSSSSSS.",
                ".SSSSSSSSSSSSSSSSSSSS.",
                "SSSSSSSSSSSSSSSSSSSSSS",
                "SSSSSSSSSSSSSSSSSSSSSS"
            ]
            drawGrid(ctx, rows: rows, px: 4, palette: ["W": W, "C": C, "Y": Y, "K": K, "S": S])
        }

        // Blown Silo Crater (22x10 -> 88x40)
        add("retro_siloRuined", 88, 40, nil) { ctx in
            let rows = [
                "......................",
                "......................",
                "......................",
                ".....R..........R.....",
                "....OR...Y..Y...RO....",
                "...SSRO..ORRO..ORSS...",
                "..SSSSSSORRRROSSSSSS..",
                ".SSSSSSSSSSSSSSSSSSSS.",
                "SSSSSSSSSSSSSSSSSSSSSS",
                "SSSSSSSSSSSSSSSSSSSSSS"
            ]
            drawGrid(ctx, rows: rows, px: 4, palette: ["R": R, "O": O, "Y": Y, "S": Art.rgb(0.42, 0.35, 0.38)])
        }

        // Pyramid ABM stock icon (5x8 -> 20x32)
        add("retro_abmStock", 20, 32, nil) { ctx in
            let rows = [
                "..C..",
                "..W..",
                "..W..",
                "..W..",
                ".WWW.",
                ".W.W.",
                "R...R",
                "R...R"
            ]
            drawGrid(ctx, rows: rows, px: 4, palette: ["W": W, "C": C, "R": R])
        }

        // Enemy ICBM warhead pixel tip (5x5 -> 20x20)
        add("retro_icbmHead", 20, 20, nil) { ctx in
            let rows = [
                "..Y..",
                ".YRY.",
                "YRWRY",
                ".YRY.",
                "..Y.."
            ]
            drawGrid(ctx, rows: rows, px: 4, palette: ["W": W, "Y": Y, "R": R])
        }

        // Player ABM warhead pixel tip (5x5 -> 20x20)
        add("retro_abmHead", 20, 20, nil) { ctx in
            let rows = [
                "..C..",
                ".CWC.",
                "CWWWC",
                ".CWC.",
                "..C.."
            ]
            drawGrid(ctx, rows: rows, px: 4, palette: ["W": W, "C": C])
        }

        // Classic 1980 strategic bomber facing +x (16x10 -> 64x40)
        add("retro_bomber", 64, 40, nil) { ctx in
            let rows = [
                "....RR..........",
                "....YYY.........",
                "...YYYYY........",
                "..WWWWWWWWWW....",
                "RRWWWWWWWWWWWW..",
                "WWWWWWWWWWWWWWWC",
                "RRWWWWWWWWWWWW..",
                "..WWWWWWWWWW....",
                "...YYYYY........",
                "....RR.........."
            ]
            drawGrid(ctx, rows: rows, px: 4, palette: ["W": W, "Y": Y, "R": R, "C": C])
        }

        // Classic 1980 killer satellite (12x12 -> 48x48)
        add("retro_satellite", 48, 48, nil) { ctx in
            let rows = [
                "C..........C",
                ".C........C.",
                "..Y..YY..Y..",
                "...YYYYYY...",
                "..YYRRRRYY..",
                "..YYRWWYYY..",
                "..YYRWWYYY..",
                "..YYRRRRYY..",
                "...YYYYYY...",
                "..Y..YY..Y..",
                ".C........C.",
                "C..........C"
            ]
            drawGrid(ctx, rows: rows, px: 4, palette: ["W": W, "Y": Y, "R": R, "C": C])
        }

        // Classic 1980 flashing smart bomb (9x9 -> 36x36)
        add("retro_smartBomb", 36, 36, nil) { ctx in
            let rows = [
                "....M....",
                "...MWM...",
                "..MYYYM..",
                ".MYKKKYM.",
                "MWYKWKYWM",
                ".MYKKKYM.",
                "..MYYYM..",
                "...MWM...",
                "....M...."
            ]
            drawGrid(ctx, rows: rows, px: 4, palette: ["M": M, "W": W, "Y": Y, "K": K])
        }

        // Stepped crisp pixel circle explosion (32x32 grid -> 128x128)
        add("retro_explosion", 128, 128, nil) { ctx in
            ctx.saveGState()
            ctx.setAllowsAntialiasing(false)
            ctx.setShouldAntialias(false)
            ctx.setFillColor(W)
            let n = 32
            let px = 4
            let c = Double(n - 1) * 0.5
            let r2 = 15.2 * 15.2
            for y in 0..<n {
                for x in 0..<n {
                    let dx = Double(x) - c
                    let dy = Double(y) - c
                    if dx * dx + dy * dy <= r2 {
                        ctx.fill(CGRect(x: x * px, y: y * px, width: px, height: px))
                    }
                }
            }
            ctx.restoreGState()
        }

        // Iconic hollow-center 1980 '+' crosshair (11x11 -> 44x44)
        add("retro_crosshair", 44, 44, nil) { ctx in
            let rows = [
                ".....W.....",
                ".....W.....",
                ".....W.....",
                ".....W.....",
                ".....W.....",
                "WWWWW.WWWWW",
                ".....W.....",
                ".....W.....",
                ".....W.....",
                ".....W.....",
                ".....W....."
            ]
            drawGrid(ctx, rows: rows, px: 4, palette: ["W": W])
        }

        // Crisp 8-bit 'x' target lock marker (7x7 -> 28x28)
        add("retro_targetMark", 28, 28, nil) { ctx in
            let rows = [
                "W.....W",
                ".W...W.",
                "..W.W..",
                "...W...",
                "..W.W..",
                ".W...W.",
                "W.....W"
            ]
            drawGrid(ctx, rows: rows, px: 4, palette: ["W": W])
        }

        // Blocky 8-bit retro MISSILE COMMAND marquee logo (640x120)
        add("retro_logo", 640, 120, nil) { ctx in
            ctx.saveGState()
            ctx.setAllowsAntialiasing(false)
            ctx.setShouldAntialias(false)
            ctx.interpolationQuality = .none
            let px = 6
            let shadow = Art.rgb(0.10, 0.14, 0.35)
            let stripes = [
                Art.rgb(1.0, 0.96, 0.25),
                Art.rgb(1.0, 0.85, 0.18),
                Art.rgb(1.0, 0.56, 0.12),
                Art.rgb(1.0, 0.28, 0.16),
                Art.rgb(1.0, 0.20, 0.24),
                Art.rgb(0.24, 0.92, 1.0),
                Art.rgb(0.24, 0.92, 1.0),
                Art.rgb(0.96, 0.98, 1.0)
            ]
            func drawWord(_ word: String, centerY: Int) {
                let step = 9 * px
                let totalW = word.count * step - px
                var penX = (640 - totalW) / 2
                for ch in word {
                    let bmp = glyph8x8(ch)
                    for row in 0..<8 {
                        let bits = bmp[row]
                        let y = centerY + (7 - row) * px
                        for col in 0..<8 {
                            if (bits & (0x80 >> col)) != 0 {
                                let x = penX + col * px
                                ctx.setFillColor(shadow)
                                ctx.fill(CGRect(x: x + px, y: y - px, width: px, height: px))
                            }
                        }
                    }
                    for row in 0..<8 {
                        let bits = bmp[row]
                        let y = centerY + (7 - row) * px
                        ctx.setFillColor(stripes[row])
                        for col in 0..<8 {
                            if (bits & (0x80 >> col)) != 0 {
                                ctx.fill(CGRect(x: penX + col * px, y: y, width: px, height: px))
                            }
                        }
                    }
                    penX += step
                }
            }
            drawWord("MISSILE", centerY: 66)
            drawWord("COMMAND", centerY: 12)
            ctx.restoreGState()
        }
    }

    // MARK: - 8x8 Crisp Arcade / BBC Bitmap Font

    static func drawGlyph8x8(_ ctx: CGContext, ch: Character, origin: CGPoint, px: CGFloat) {
        ctx.saveGState()
        ctx.setAllowsAntialiasing(false)
        ctx.setShouldAntialias(false)
        ctx.interpolationQuality = .none
        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        let rows = glyph8x8(ch)
        for row in 0..<8 {
            let bits = rows[row]
            let y = origin.y + CGFloat(7 - row) * px
            for col in 0..<8 {
                if (bits & (0x80 >> col)) != 0 {
                    ctx.fill(CGRect(x: origin.x + CGFloat(col) * px, y: y, width: px, height: px))
                }
            }
        }
        ctx.restoreGState()
    }

    static func glyph8x8(_ raw: Character) -> [UInt8] {
        let ch: Character = raw.isASCII ? Character(raw.uppercased()) : raw
        if let g = table8x8[ch] { return g }
        return table8x8[" "]!
    }

    private static let table8x8: [Character: [UInt8]] = [
        " ": [0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00],
        "!": [0x18, 0x18, 0x18, 0x18, 0x18, 0x00, 0x18, 0x00],
        "\"": [0x66, 0x66, 0x66, 0x00, 0x00, 0x00, 0x00, 0x00],
        "#": [0x36, 0x7F, 0x36, 0x36, 0x7F, 0x36, 0x00, 0x00],
        "$": [0x18, 0x3E, 0x60, 0x3C, 0x06, 0x7C, 0x18, 0x00],
        "%": [0x62, 0x64, 0x08, 0x10, 0x26, 0x46, 0x00, 0x00],
        "&": [0x38, 0x4C, 0x38, 0x4E, 0x4C, 0x3A, 0x00, 0x00],
        "'": [0x18, 0x18, 0x30, 0x00, 0x00, 0x00, 0x00, 0x00],
        "(": [0x0C, 0x18, 0x30, 0x30, 0x18, 0x0C, 0x00, 0x00],
        ")": [0x30, 0x18, 0x0C, 0x0C, 0x18, 0x30, 0x00, 0x00],
        "*": [0x00, 0x66, 0x3C, 0xFF, 0x3C, 0x66, 0x00, 0x00],
        "+": [0x00, 0x18, 0x18, 0x7E, 0x18, 0x18, 0x00, 0x00],
        ",": [0x00, 0x00, 0x00, 0x00, 0x18, 0x18, 0x30, 0x00],
        "-": [0x00, 0x00, 0x00, 0x7E, 0x00, 0x00, 0x00, 0x00],
        ".": [0x00, 0x00, 0x00, 0x00, 0x00, 0x18, 0x18, 0x00],
        "/": [0x06, 0x0C, 0x18, 0x30, 0x60, 0x40, 0x00, 0x00],
        "0": [0x3C, 0x66, 0x6E, 0x76, 0x66, 0x66, 0x3C, 0x00],
        "1": [0x18, 0x38, 0x18, 0x18, 0x18, 0x18, 0x7E, 0x00],
        "2": [0x3C, 0x66, 0x06, 0x1C, 0x30, 0x60, 0x7E, 0x00],
        "3": [0x3C, 0x66, 0x06, 0x1C, 0x06, 0x66, 0x3C, 0x00],
        "4": [0x0C, 0x1C, 0x3C, 0x6C, 0x7E, 0x0C, 0x0C, 0x00],
        "5": [0x7E, 0x60, 0x7C, 0x06, 0x06, 0x66, 0x3C, 0x00],
        "6": [0x1C, 0x30, 0x60, 0x7C, 0x66, 0x66, 0x3C, 0x00],
        "7": [0x7E, 0x06, 0x0C, 0x18, 0x30, 0x30, 0x30, 0x00],
        "8": [0x3C, 0x66, 0x66, 0x3C, 0x66, 0x66, 0x3C, 0x00],
        "9": [0x3C, 0x66, 0x66, 0x3E, 0x06, 0x0C, 0x38, 0x00],
        ":": [0x00, 0x18, 0x18, 0x00, 0x18, 0x18, 0x00, 0x00],
        ";": [0x00, 0x18, 0x18, 0x00, 0x18, 0x18, 0x30, 0x00],
        "<": [0x0C, 0x18, 0x30, 0x60, 0x30, 0x18, 0x0C, 0x00],
        "=": [0x00, 0x00, 0x7E, 0x00, 0x7E, 0x00, 0x00, 0x00],
        ">": [0x30, 0x18, 0x0C, 0x06, 0x0C, 0x18, 0x30, 0x00],
        "?": [0x3C, 0x66, 0x06, 0x1C, 0x18, 0x00, 0x18, 0x00],
        "@": [0x3C, 0x66, 0x6E, 0x6E, 0x60, 0x62, 0x3C, 0x00],
        "A": [0x3C, 0x66, 0x66, 0x7E, 0x66, 0x66, 0x66, 0x00],
        "B": [0x7C, 0x66, 0x66, 0x7C, 0x66, 0x66, 0x7C, 0x00],
        "C": [0x3C, 0x66, 0x60, 0x60, 0x60, 0x66, 0x3C, 0x00],
        "D": [0x78, 0x6C, 0x66, 0x66, 0x66, 0x6C, 0x78, 0x00],
        "E": [0x7E, 0x60, 0x60, 0x7C, 0x60, 0x60, 0x7E, 0x00],
        "F": [0x7E, 0x60, 0x60, 0x7C, 0x60, 0x60, 0x60, 0x00],
        "G": [0x3C, 0x66, 0x60, 0x6E, 0x66, 0x66, 0x3E, 0x00],
        "H": [0x66, 0x66, 0x66, 0x7E, 0x66, 0x66, 0x66, 0x00],
        "I": [0x3C, 0x18, 0x18, 0x18, 0x18, 0x18, 0x3C, 0x00],
        "J": [0x1E, 0x0C, 0x0C, 0x0C, 0x6C, 0x6C, 0x38, 0x00],
        "K": [0x66, 0x6C, 0x78, 0x70, 0x78, 0x6C, 0x66, 0x00],
        "L": [0x60, 0x60, 0x60, 0x60, 0x60, 0x60, 0x7E, 0x00],
        "M": [0x63, 0x77, 0x7F, 0x6B, 0x63, 0x63, 0x63, 0x00],
        "N": [0x66, 0x76, 0x7E, 0x7E, 0x6E, 0x66, 0x66, 0x00],
        "O": [0x3C, 0x66, 0x66, 0x66, 0x66, 0x66, 0x3C, 0x00],
        "P": [0x7C, 0x66, 0x66, 0x7C, 0x60, 0x60, 0x60, 0x00],
        "Q": [0x3C, 0x66, 0x66, 0x66, 0x6A, 0x6C, 0x36, 0x00],
        "R": [0x7C, 0x66, 0x66, 0x7C, 0x6C, 0x66, 0x66, 0x00],
        "S": [0x3C, 0x66, 0x60, 0x3C, 0x06, 0x66, 0x3C, 0x00],
        "T": [0x7E, 0x18, 0x18, 0x18, 0x18, 0x18, 0x18, 0x00],
        "U": [0x66, 0x66, 0x66, 0x66, 0x66, 0x66, 0x3C, 0x00],
        "V": [0x66, 0x66, 0x66, 0x66, 0x66, 0x3C, 0x18, 0x00],
        "W": [0x63, 0x63, 0x63, 0x6B, 0x7F, 0x77, 0x63, 0x00],
        "X": [0x66, 0x66, 0x3C, 0x18, 0x3C, 0x66, 0x66, 0x00],
        "Y": [0x66, 0x66, 0x66, 0x3C, 0x18, 0x18, 0x18, 0x00],
        "Z": [0x7E, 0x06, 0x0C, 0x18, 0x30, 0x60, 0x7E, 0x00],
        "_": [0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x7E, 0x00],
        "·": [0x00, 0x00, 0x00, 0x18, 0x18, 0x00, 0x00, 0x00],
        "×": [0x00, 0x66, 0x3C, 0x18, 0x3C, 0x66, 0x00, 0x00],
        "←": [0x00, 0x18, 0x30, 0x7E, 0x30, 0x18, 0x00, 0x00],
        "↑": [0x18, 0x3C, 0x7E, 0x18, 0x18, 0x18, 0x00, 0x00],
        "→": [0x00, 0x18, 0x0C, 0x7E, 0x0C, 0x18, 0x00, 0x00],
        "↓": [0x18, 0x18, 0x18, 0x7E, 0x3C, 0x18, 0x00, 0x00],
        "–": [0x00, 0x00, 0x00, 0x7E, 0x00, 0x00, 0x00, 0x00],
        "—": [0x00, 0x00, 0x00, 0xFF, 0x00, 0x00, 0x00, 0x00],
        "›": [0x00, 0x30, 0x18, 0x0C, 0x18, 0x30, 0x00, 0x00],
        "✕": [0x00, 0x66, 0x3C, 0x18, 0x3C, 0x66, 0x00, 0x00],
        "□": [0x00, 0x7E, 0x42, 0x42, 0x42, 0x7E, 0x00, 0x00],
        "○": [0x00, 0x3C, 0x42, 0x42, 0x42, 0x3C, 0x00, 0x00],
        "△": [0x00, 0x18, 0x24, 0x42, 0x7E, 0x00, 0x00, 0x00],
    ]
}
