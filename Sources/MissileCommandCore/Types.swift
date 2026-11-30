import Foundation

public enum Playfield {
    public static let width: Double = 1024.0
    public static let height: Double = 768.0
    public static let hudBottom: Double = 64.0
    public static let groundY: Double = 664.0
    public static let crosshairMinY: Double = 68.0
    public static let crosshairMaxY: Double = 650.0
    public static let crosshairMarginX: Double = 14.0

    public static let siloXs: [Double] = [92.0, 512.0, 932.0]
    public static let siloLaunchY: Double = 640.0
    public static let cityXs: [Double] = [200.0, 304.0, 408.0, 616.0, 720.0, 824.0]
    public static let cityBaseY: Double = 664.0
}

public struct Vec2: Equatable, Hashable, Sendable {
    public var x: Double
    public var y: Double

    public init(_ x: Double = 0, _ y: Double = 0) {
        self.x = x
        self.y = y
    }

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    public static let zero = Vec2(0, 0)

    public var lengthSquared: Double { x * x + y * y }
    public var length: Double { sqrt(lengthSquared) }

    public func distance(to other: Vec2) -> Double {
        (other - self).length
    }

    public func normalized() -> Vec2 {
        let len = length
        guard len > 1e-9 else { return .zero }
        return Vec2(x / len, y / len)
    }

    public static func + (lhs: Vec2, rhs: Vec2) -> Vec2 {
        Vec2(lhs.x + rhs.x, lhs.y + rhs.y)
    }

    public static func - (lhs: Vec2, rhs: Vec2) -> Vec2 {
        Vec2(lhs.x - rhs.x, lhs.y - rhs.y)
    }

    public static func * (lhs: Vec2, rhs: Double) -> Vec2 {
        Vec2(lhs.x * rhs, lhs.y * rhs)
    }

    public static func * (lhs: Double, rhs: Vec2) -> Vec2 {
        Vec2(lhs * rhs.x, lhs * rhs.y)
    }

    public static func / (lhs: Vec2, rhs: Double) -> Vec2 {
        Vec2(lhs.x / rhs, lhs.y / rhs)
    }
}

public struct ColorRGBA: Equatable, Sendable {
    public var r: Float
    public var g: Float
    public var b: Float
    public var a: Float

    public init(r: Float, g: Float, b: Float, a: Float = 1.0) {
        self.r = r
        self.g = g
        self.b = b
        self.a = a
    }

    public init(hex: UInt32, alpha: Float = 1.0) {
        self.r = Float((hex >> 16) & 0xFF) / 255.0
        self.g = Float((hex >> 8) & 0xFF) / 255.0
        self.b = Float(hex & 0xFF) / 255.0
        self.a = alpha
    }

    public func scaled(_ factor: Float, alpha: Float? = nil) -> ColorRGBA {
        ColorRGBA(r: r * factor, g: g * factor, b: b * factor, a: alpha ?? a)
    }

    public func withAlpha(_ alpha: Float) -> ColorRGBA {
        ColorRGBA(r: r, g: g, b: b, a: alpha)
    }

    public static let black = ColorRGBA(r: 0, g: 0, b: 0, a: 1)
    public static let white = ColorRGBA(r: 1, g: 1, b: 1, a: 1)
}

public enum SiloSlot: Int, CaseIterable, Codable, Sendable {
    case left = 0
    case center = 1
    case right = 2

    public var label: String {
        switch self {
        case .left: return "ALPHA"
        case .center: return "DELTA"
        case .right: return "OMEGA"
        }
    }

    public var x: Double {
        Playfield.siloXs[rawValue]
    }

    public var launchSpeed: Double {
        self == .center ? 980.0 : 520.0
    }
}

public enum DisplayMode: Int, CaseIterable, Codable, Sendable {
    case phosphorHD = 0
    case arcadeCRT = 1
    case pureCrisp = 2

    public var title: String {
        switch self {
        case .phosphorHD: return "Phosphor HD"
        case .arcadeCRT: return "Arcade CRT"
        case .pureCrisp: return "Pure Crisp"
        }
    }

    public func next() -> DisplayMode {
        let all = DisplayMode.allCases
        return all[(rawValue + 1) % all.count]
    }
}

public enum MouseFireMode: Int, CaseIterable, Codable, Sendable {
    case smartNearest = 0
    case threeButtonSilos = 1

    public var title: String {
        switch self {
        case .smartNearest: return "Smart Nearest + Fast Center (Right)"
        case .threeButtonSilos: return "3-Button Silos (L/M/R)"
        }
    }
}

public enum InputGlyphStyle: Int, Equatable, Sendable {
    case keyboardMouse = 0
    case playStation = 1
    case xbox = 2
}

public struct BonusTallyState: Equatable, Sendable {
    public var remainingMissilesTotal: Int
    public var missilesCounted: Int
    public var survivingCitiesTotal: Int
    public var survivingCityIndices: [Int]
    public var citiesCounted: Int
    public var missilePointsAdded: Int
    public var cityPointsAdded: Int
    public var bonusCityRestoredIndex: Int?
    public var stepTimer: Double
    public var phase: TallyStep

    public enum TallyStep: Equatable, Sendable {
        case countingMissiles
        case pauseBetween
        case countingCities
        case bonusCityBanner
        case donePause
    }

    public init(
        remainingMissilesTotal: Int,
        survivingCityIndices: [Int]
    ) {
        self.remainingMissilesTotal = remainingMissilesTotal
        self.missilesCounted = 0
        self.survivingCitiesTotal = survivingCityIndices.count
        self.survivingCityIndices = survivingCityIndices
        self.citiesCounted = 0
        self.missilePointsAdded = 0
        self.cityPointsAdded = 0
        self.bonusCityRestoredIndex = nil
        self.stepTimer = 0.25
        self.phase = remainingMissilesTotal > 0 ? .countingMissiles : (survivingCityIndices.isEmpty ? .donePause : .countingCities)
    }
}

public struct HighScoreEntryState: Equatable, Sendable {
    public static let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789 ")
    public var letters: [Int] = [0, 0, 0] // indices into alphabet ('A', 'A', 'A')
    public var activeSlot: Int = 0
    public var score: Int
    public var wave: Int

    public init(score: Int, wave: Int) {
        self.score = score
        self.wave = wave
    }

    public var initialsString: String {
        String(letters.map { Self.alphabet[$0] })
    }
}

public enum GamePhase: Equatable, Sendable {
    case title
    case waveIntro(timer: Double)
    case playing
    case fastForwardDoom
    case waveClearDelay(timer: Double)
    case bonusTally(BonusTallyState)
    case gameOverBlast(timer: Double)
    case highScoreEntry(HighScoreEntryState)
    case gameOverScreen
}

public enum GameSoundEvent: Equatable, Sendable {
    case siloLaunch(SiloSlot, Float)
    case explosion(intensity: Float, x: Float)
    case cityDestroyed(x: Float)
    case siloDestroyed(x: Float)
    case waveStart
    case lowAmmo
    case emptySilo
    case bonusMissileTick(Int)
    case bonusCityTick(Int)
    case bonusCityAwarded
    case gameOverBlast
    case smartBombAlert
}

public enum HapticEvent: Equatable, Sendable {
    case launch(SiloSlot)
    case explosion(intensity: Float)
    case cityHit
    case gameOver
}
