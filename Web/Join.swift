import AppleShims
import MissileCommandCore

/// What the page and the tests ask of this game (see BBCGameKit/Web/Sources/Game/WebMain.swift).
extension WebGame {
    /// True while initials are being typed, when the number keys are letters of a name and not function keys.
    var isTyping: Bool { if case .highScoreEntry = scene.engine.phase { return true }; return false }

    /// 1, 2 and 3 fire the batteries. Paused, they are F1, F2 and F3 again, so that 1 and 2 carry on.
    var numberKeysInPlay: Int { testState(4) == 1 && !scene.engine.isPaused ? 3 : 0 }

    func testState(_ which: Int32) -> Double {
        let e = scene.engine
        switch which {
        case 0: return Double(e.score)
        case 1: return Double(e.aliveCityCount)
        case 2: return Double(e.wave)
        case 3: return Double(e.enemyMissiles.count + e.smartBombs.count + e.flyers.count)
        case 4:
            switch e.phase {
            case .title: return 0
            case .highScoreEntry: return 2
            case .gameOverBlast, .gameOverScreen: return 3
            default: return 1
            }
        case 6: return e.isPaused ? 1 : 0
        case 8, 9, 10: return Double(e.silos[Int(which) - 8].ammo)       // the batteries, from the left
        default: return e.crosshair.x
        }
    }

    /// 0 adds points, 1 loses every city, 2 puts a slow missile just above the crosshair, 3 goes that many waves on, 4 sends smart bombs.
    func testSet(_ which: Int32, _ value: Int) {
        let e = scene.engine, at = e.crosshair
        switch which {
        case 0: e.addPointsForTesting(value)
        case 1: for i in 0..<6 { e.destroyCityForTesting(index: i) }
        case 2: e.spawnTestEnemyICBM(origin: Vec2(at.x, at.y - 20), target: Vec2(at.x, Playfield.groundY), speed: 10)
        case 3: e.setTestWave(e.wave + value)
        default: for x in [200.0, 512, 824] { e.spawnTestSmartBomb(origin: Vec2(x, 120), target: Vec2(x, Playfield.groundY)) }
        }
    }
}
