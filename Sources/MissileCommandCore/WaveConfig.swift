import Foundation

public enum ScoringRules {
    public static let icbmPoints = 25
    public static let flyerPoints = 100
    public static let smartBombPoints = 125
    public static let unusedMissilePoints = 5
    public static let survivingCityPoints = 100
    public static let bonusCityInterval = 10_000
}

public struct WaveConfig: Equatable, Sendable {
    public let wave: Int
    public let multiplier: Int
    public let totalICBMs: Int
    public let icbmSpeed: Double
    public let maxSimultaneousEnemies: Int
    public let spawnInterval: Double
    public let salvoMin: Int
    public let salvoMax: Int
    public let mirvSplitChance: Double
    public let maxSplitChildren: Int
    public let flyerCount: Int
    public let smartBombCount: Int
    public let smartBombSpeed: Double

    public static func multiplier(forWave wave: Int) -> Int {
        switch max(1, wave) {
        case 1...2: return 1
        case 3...4: return 2
        case 5...6: return 3
        case 7...8: return 4
        case 9...10: return 5
        default: return 6
        }
    }

    public static func config(forWave wave: Int) -> WaveConfig {
        let w = max(1, wave)
        let mult = multiplier(forWave: w)

        let totalICBMs = min(38, 12 + (w - 1) * 2 + (w > 6 ? (w - 6) : 0))
        let icbmSpeed = min(195.0, 48.0 + Double(w - 1) * 10.5)
        let maxSimul = min(14, 4 + (w - 1))
        let spawnInterval = max(0.55, 1.75 - Double(w - 1) * 0.11)
        let salvoMin = w >= 4 ? 2 : 1
        let salvoMax = min(5, 2 + w / 3)
        let mirvChance = w == 1 ? 0.14 : min(0.52, 0.18 + Double(w - 1) * 0.04)
        let maxChildren = w >= 5 ? 3 : 2

        let flyerCount: Int
        if w == 1 {
            flyerCount = 0
        } else if w <= 3 {
            flyerCount = 1
        } else if w <= 7 {
            flyerCount = 2
        } else {
            flyerCount = min(4, 2 + (w - 6) / 2)
        }

        let smartBombCount: Int
        if w < 6 {
            smartBombCount = 0
        } else {
            smartBombCount = min(7, 1 + (w - 6))
        }
        let smartBombSpeed = min(155.0, 74.0 + Double(max(0, w - 6)) * 8.0)

        return WaveConfig(
            wave: w,
            multiplier: mult,
            totalICBMs: totalICBMs,
            icbmSpeed: icbmSpeed,
            maxSimultaneousEnemies: maxSimul,
            spawnInterval: spawnInterval,
            salvoMin: salvoMin,
            salvoMax: salvoMax,
            mirvSplitChance: mirvChance,
            maxSplitChildren: maxChildren,
            flyerCount: flyerCount,
            smartBombCount: smartBombCount,
            smartBombSpeed: smartBombSpeed
        )
    }
}
