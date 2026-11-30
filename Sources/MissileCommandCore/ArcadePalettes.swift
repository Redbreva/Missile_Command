import Foundation

public struct ArcadePalette: Equatable, Sendable {
    public let name: String
    public let sky: ColorRGBA
    public let ground: ColorRGBA
    public let groundHighlight: ColorRGBA
    public let cityPrimary: ColorRGBA
    public let cityAccent: ColorRGBA
    public let playerTrail: ColorRGBA
    public let enemyTrail: ColorRGBA
    public let hudPrimary: ColorRGBA
    public let hudAccent: ColorRGBA
    public let crosshair: ColorRGBA
    public let explosionCycle: [ColorRGBA]
    public let lightBarRGB: (Float, Float, Float)

    public init(
        name: String,
        sky: ColorRGBA,
        ground: ColorRGBA,
        groundHighlight: ColorRGBA,
        cityPrimary: ColorRGBA,
        cityAccent: ColorRGBA,
        playerTrail: ColorRGBA,
        enemyTrail: ColorRGBA,
        hudPrimary: ColorRGBA,
        hudAccent: ColorRGBA,
        crosshair: ColorRGBA,
        explosionCycle: [ColorRGBA],
        lightBarRGB: (Float, Float, Float)
    ) {
        self.name = name
        self.sky = sky
        self.ground = ground
        self.groundHighlight = groundHighlight
        self.cityPrimary = cityPrimary
        self.cityAccent = cityAccent
        self.playerTrail = playerTrail
        self.enemyTrail = enemyTrail
        self.hudPrimary = hudPrimary
        self.hudAccent = hudAccent
        self.crosshair = crosshair
        self.explosionCycle = explosionCycle
        self.lightBarRGB = lightBarRGB
    }

    public static func == (lhs: ArcadePalette, rhs: ArcadePalette) -> Bool {
        lhs.name == rhs.name
    }
}

public enum ArcadePalettes {
    private static let standardExplosionCycle: [ColorRGBA] = [
        ColorRGBA(hex: 0xFFFFFF),
        ColorRGBA(hex: 0xFFFF3B),
        ColorRGBA(hex: 0xFF6A1A),
        ColorRGBA(hex: 0xFF1F4B),
        ColorRGBA(hex: 0x29F2FF),
        ColorRGBA(hex: 0xD84DFF)
    ]

    public static let all: [ArcadePalette] = [
        // Wave 1-2: Classic Atari 1980 Blue/Yellow/Red
        ArcadePalette(
            name: "Classic Atari",
            sky: ColorRGBA(hex: 0x02030A),
            ground: ColorRGBA(hex: 0xD8A800),
            groundHighlight: ColorRGBA(hex: 0xFFE34D),
            cityPrimary: ColorRGBA(hex: 0x1EEBFF),
            cityAccent: ColorRGBA(hex: 0x246BFF),
            playerTrail: ColorRGBA(hex: 0x2B74FF),
            enemyTrail: ColorRGBA(hex: 0xFF2B2B),
            hudPrimary: ColorRGBA(hex: 0xFF3333),
            hudAccent: ColorRGBA(hex: 0xFFE033),
            crosshair: ColorRGBA(hex: 0xFFFFFF),
            explosionCycle: standardExplosionCycle,
            lightBarRGB: (0.12, 0.72, 1.0)
        ),
        // Wave 3-4: Acid Emerald / Magenta
        ArcadePalette(
            name: "Emerald Command",
            sky: ColorRGBA(hex: 0x020806),
            ground: ColorRGBA(hex: 0x16C948),
            groundHighlight: ColorRGBA(hex: 0x62FF8E),
            cityPrimary: ColorRGBA(hex: 0xFF2EF0),
            cityAccent: ColorRGBA(hex: 0x35B8FF),
            playerTrail: ColorRGBA(hex: 0x2EFF7A),
            enemyTrail: ColorRGBA(hex: 0xFF3B66),
            hudPrimary: ColorRGBA(hex: 0x3DFF85),
            hudAccent: ColorRGBA(hex: 0xFF54F3),
            crosshair: ColorRGBA(hex: 0xFFFFFF),
            explosionCycle: standardExplosionCycle,
            lightBarRGB: (0.15, 0.95, 0.4)
        ),
        // Wave 5-6: Crimson / Electric Cyan
        ArcadePalette(
            name: "Crimson Horizon",
            sky: ColorRGBA(hex: 0x070208),
            ground: ColorRGBA(hex: 0xE02655),
            groundHighlight: ColorRGBA(hex: 0xFF7096),
            cityPrimary: ColorRGBA(hex: 0x26F7FF),
            cityAccent: ColorRGBA(hex: 0xFFE842),
            playerTrail: ColorRGBA(hex: 0x37F0FF),
            enemyTrail: ColorRGBA(hex: 0xFFB020),
            hudPrimary: ColorRGBA(hex: 0xFF4778),
            hudAccent: ColorRGBA(hex: 0x3EF7FF),
            crosshair: ColorRGBA(hex: 0xFFFFFF),
            explosionCycle: standardExplosionCycle,
            lightBarRGB: (1.0, 0.2, 0.35)
        ),
        // Wave 7-8: Violet Pulse / Amber
        ArcadePalette(
            name: "Ultraviolet",
            sky: ColorRGBA(hex: 0x05020C),
            ground: ColorRGBA(hex: 0x9B3BFF),
            groundHighlight: ColorRGBA(hex: 0xCD96FF),
            cityPrimary: ColorRGBA(hex: 0xFFE638),
            cityAccent: ColorRGBA(hex: 0x2CE6FF),
            playerTrail: ColorRGBA(hex: 0xFFDF3B),
            enemyTrail: ColorRGBA(hex: 0xFF335C),
            hudPrimary: ColorRGBA(hex: 0xC678FF),
            hudAccent: ColorRGBA(hex: 0xFFE638),
            crosshair: ColorRGBA(hex: 0xFFFFFF),
            explosionCycle: standardExplosionCycle,
            lightBarRGB: (0.68, 0.28, 1.0)
        ),
        // Wave 9-10: Cobalt Steel / Solar Orange
        ArcadePalette(
            name: "Cobalt Strike",
            sky: ColorRGBA(hex: 0x02050D),
            ground: ColorRGBA(hex: 0x286CFF),
            groundHighlight: ColorRGBA(hex: 0x78A8FF),
            cityPrimary: ColorRGBA(hex: 0xFF8C1A),
            cityAccent: ColorRGBA(hex: 0xFFEE52),
            playerTrail: ColorRGBA(hex: 0x3CEBFF),
            enemyTrail: ColorRGBA(hex: 0xFF4724),
            hudPrimary: ColorRGBA(hex: 0x619CFF),
            hudAccent: ColorRGBA(hex: 0xFF9F2E),
            crosshair: ColorRGBA(hex: 0xFFFFFF),
            explosionCycle: standardExplosionCycle,
            lightBarRGB: (0.2, 0.5, 1.0)
        ),
        // Wave 11-12: Neon Cyan / Gold
        ArcadePalette(
            name: "Cyan Overdrive",
            sky: ColorRGBA(hex: 0x01090C),
            ground: ColorRGBA(hex: 0x00C8D4),
            groundHighlight: ColorRGBA(hex: 0x6CF9FF),
            cityPrimary: ColorRGBA(hex: 0xFFD924),
            cityAccent: ColorRGBA(hex: 0xFF3B9A),
            playerTrail: ColorRGBA(hex: 0x52FFFB),
            enemyTrail: ColorRGBA(hex: 0xFF2E5E),
            hudPrimary: ColorRGBA(hex: 0x4DF5FF),
            hudAccent: ColorRGBA(hex: 0xFFE047),
            crosshair: ColorRGBA(hex: 0xFFFFFF),
            explosionCycle: standardExplosionCycle,
            lightBarRGB: (0.0, 0.85, 0.92)
        ),
        // Wave 13-14: Solar Flare / Ice Blue
        ArcadePalette(
            name: "Solar Flare",
            sky: ColorRGBA(hex: 0x0A0302),
            ground: ColorRGBA(hex: 0xF05D16),
            groundHighlight: ColorRGBA(hex: 0xFFA54D),
            cityPrimary: ColorRGBA(hex: 0x62E6FF),
            cityAccent: ColorRGBA(hex: 0xFFF375),
            playerTrail: ColorRGBA(hex: 0x54E3FF),
            enemyTrail: ColorRGBA(hex: 0xFF2828),
            hudPrimary: ColorRGBA(hex: 0xFF7B33),
            hudAccent: ColorRGBA(hex: 0x70ECFF),
            crosshair: ColorRGBA(hex: 0xFFFFFF),
            explosionCycle: standardExplosionCycle,
            lightBarRGB: (1.0, 0.42, 0.1)
        ),
        // Wave 15-16: Ghost White / Red
        ArcadePalette(
            name: "High Alert",
            sky: ColorRGBA(hex: 0x050509),
            ground: ColorRGBA(hex: 0xB8C4E0),
            groundHighlight: ColorRGBA(hex: 0xFFFFFF),
            cityPrimary: ColorRGBA(hex: 0xFF3B4D),
            cityAccent: ColorRGBA(hex: 0x33EAFF),
            playerTrail: ColorRGBA(hex: 0x42EAFF),
            enemyTrail: ColorRGBA(hex: 0xFF3344),
            hudPrimary: ColorRGBA(hex: 0xFFFFFF),
            hudAccent: ColorRGBA(hex: 0xFF4757),
            crosshair: ColorRGBA(hex: 0xFFE033),
            explosionCycle: standardExplosionCycle,
            lightBarRGB: (0.95, 0.95, 1.0)
        )
    ]

    public static func palette(forWave wave: Int) -> ArcadePalette {
        let clamped = max(1, wave)
        let idx = ((clamped - 1) / 2) % all.count
        return all[idx]
    }
}
