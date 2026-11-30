import XCTest
@testable import MissileCommandCore

final class GameEngineTests: XCTestCase {

    private func makeTempScoreStore() -> (HighScoreStore, URL) {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("MissileCommandTests-\(UUID().uuidString)", isDirectory: true)
        let file = dir.appendingPathComponent("highscores.json")
        return (HighScoreStore(fileURL: file), dir)
    }

    private func startActiveWave(_ engine: GameEngine) {
        engine.startNewGame()
        // Advance past waveIntro (1.9s)
        for _ in 0..<200 {
            engine.update(dt: 0.01)
            if case .playing = engine.phase { break }
        }
        _ = engine.drainSoundEvents()
        _ = engine.drainHapticEvents()
    }

    func testWaveMultiplierTable() {
        XCTAssertEqual(WaveConfig.multiplier(forWave: 1), 1)
        XCTAssertEqual(WaveConfig.multiplier(forWave: 2), 1)
        XCTAssertEqual(WaveConfig.multiplier(forWave: 3), 2)
        XCTAssertEqual(WaveConfig.multiplier(forWave: 4), 2)
        XCTAssertEqual(WaveConfig.multiplier(forWave: 5), 3)
        XCTAssertEqual(WaveConfig.multiplier(forWave: 6), 3)
        XCTAssertEqual(WaveConfig.multiplier(forWave: 7), 4)
        XCTAssertEqual(WaveConfig.multiplier(forWave: 8), 4)
        XCTAssertEqual(WaveConfig.multiplier(forWave: 9), 5)
        XCTAssertEqual(WaveConfig.multiplier(forWave: 10), 5)
        XCTAssertEqual(WaveConfig.multiplier(forWave: 11), 6)
        XCTAssertEqual(WaveConfig.multiplier(forWave: 15), 6)
    }

    func testSiloSpeedsAmmoCountdownAndLowOutEvents() {
        let (store, dir) = makeTempScoreStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        let engine = GameEngine(highScoreStore: store)
        startActiveWave(engine)

        XCTAssertGreaterThan(SiloSlot.center.launchSpeed, SiloSlot.left.launchSpeed * 1.5)
        XCTAssertEqual(engine.silos[SiloSlot.center.rawValue].ammo, 10)

        engine.setCrosshair(logicalPos: Vec2(512, 300))

        // Fire 7 times -> reaches 3 remaining -> emits .lowAmmo
        for _ in 0..<7 {
            XCTAssertTrue(engine.fire(silo: .center))
        }
        XCTAssertEqual(engine.silos[SiloSlot.center.rawValue].ammo, 3)
        let eventsAtThree = engine.drainSoundEvents()
        XCTAssertTrue(eventsAtThree.contains(.lowAmmo))

        // Fire remaining 3 -> reaches 0 -> next fire emits .emptySilo
        for _ in 0..<3 {
            XCTAssertTrue(engine.fire(silo: .center))
        }
        _ = engine.drainSoundEvents()
        XCTAssertEqual(engine.silos[SiloSlot.center.rawValue].ammo, 0)

        XCTAssertFalse(engine.fire(silo: .center))
        let eventsWhenEmpty = engine.drainSoundEvents()
        XCTAssertTrue(eventsWhenEmpty.contains(.emptySilo))
    }

    func testFireNearestSelectsClosestAndFallsBack() {
        let (store, dir) = makeTempScoreStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        let engine = GameEngine(highScoreStore: store)
        startActiveWave(engine)

        // Aim near Left silo
        engine.setCrosshair(logicalPos: Vec2(100, 300))
        XCTAssertEqual(engine.fireNearest(), .left)

        // Aim near Right silo
        engine.setCrosshair(logicalPos: Vec2(920, 300))
        XCTAssertEqual(engine.fireNearest(), .right)

        // Aim near Center silo
        engine.setCrosshair(logicalPos: Vec2(512, 300))
        XCTAssertEqual(engine.fireNearest(), .center)

        // Destroy center silo and aim near center -> falls back to left or right
        engine.destroySiloForTesting(slot: .center)
        engine.setCrosshair(logicalPos: Vec2(450, 300))
        XCTAssertEqual(engine.fireNearest(), .left)

        // Empty left silo -> falls back to right
        engine.setSiloAmmoForTesting(slot: .left, ammo: 0)
        XCTAssertEqual(engine.fireNearest(), .right)
    }

    func testPlayerMissileDestroysICBMTriggersChainReactionAndAwardsMultipliedScore() {
        let (store, dir) = makeTempScoreStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        let engine = GameEngine(highScoreStore: store)
        startActiveWave(engine)
        engine.clearWaveSpawnsForTesting()
        engine.setTestWave(3) // Multiplier = 2x

        // Spawn an enemy ICBM heading down through (512, 300)
        engine.spawnTestEnemyICBM(origin: Vec2(512, 260), target: Vec2(512, 660), speed: 20.0)
        engine.setCrosshair(logicalPos: Vec2(512, 290))
        XCTAssertTrue(engine.fire(silo: .center))

        // Step simulation until ABM reaches target and intercepts the ICBM
        for _ in 0..<90 {
            engine.update(dt: 1.0 / 60.0)
            if engine.enemyMissiles.isEmpty { break }
        }

        XCTAssertTrue(engine.enemyMissiles.isEmpty)
        // 25 * 2 = 50 points
        XCTAssertEqual(engine.score, 50)
        // Chain reaction explosion should have been created
        XCTAssertTrue(engine.explosions.contains(where: { $0.isChainReaction }))
    }

    func testSmartBombEvadesBlockingExplosion() {
        let (store, dir) = makeTempScoreStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        let engine = GameEngine(highScoreStore: store)
        startActiveWave(engine)
        engine.clearWaveSpawnsForTesting()

        // Smart bomb at (500, 200) heading straight down toward (500, 660)
        engine.spawnTestSmartBomb(origin: Vec2(500, 200), target: Vec2(500, 660), speed: 95.0)
        // Blocking explosion slightly below and right at (510, 255)
        engine.spawnTestExplosion(pos: Vec2(510, 255), maxRadius: 48.0)

        for _ in 0..<25 {
            engine.update(dt: 1.0 / 60.0)
        }

        guard let bomb = engine.smartBombs.first else {
            XCTFail("Smart bomb should have dodged instead of hitting the explosion")
            return
        }
        // Without evasion, x would stay 500.0; evasion must steer horizontally away from x=510
        XCTAssertLessThan(bomb.pos.x, 495.0)
    }

    func testBonusCityAwardedAt10000AndRestoresDestroyedCityInBonusTally() {
        let (store, dir) = makeTempScoreStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        let engine = GameEngine(highScoreStore: store)
        startActiveWave(engine)
        engine.clearWaveSpawnsForTesting()

        // Cross 10,000 while all 6 cities are alive -> banked
        engine.addPointsForTesting(10_050)
        XCTAssertEqual(engine.bonusCitiesBanked, 1)

        // Destroy city 2 and let wave end cleanly
        engine.destroyCityForTesting(index: 2)
        XCTAssertEqual(engine.aliveCityCount, 5)

        // Run simulation through waveClearDelay -> bonusTally -> Wave 2 waveIntro
        for _ in 0..<800 {
            engine.update(dt: 1.0 / 60.0)
            if engine.wave == 2 { break }
        }

        XCTAssertEqual(engine.wave, 2)
        XCTAssertEqual(engine.aliveCityCount, 6)
        XCTAssertEqual(engine.bonusCitiesBanked, 0)
        // Score should include 10,050 + 30*5 + 5*100 = 10,700
        XCTAssertEqual(engine.score, 10_700)
    }

    func testWaveBonusTallyAddsAccuratePointsAndRefillsSilos() {
        let (store, dir) = makeTempScoreStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        let engine = GameEngine(highScoreStore: store)
        startActiveWave(engine)
        engine.clearWaveSpawnsForTesting()
        engine.setTestWave(3) // 2x multiplier

        // Use 4 missiles from center silo -> 26 remaining missiles, 6 alive cities
        for _ in 0..<4 {
            XCTAssertTrue(engine.fire(silo: .center))
        }

        // Wait for ABM explosions to finish and bonus tally to advance to wave 4
        for _ in 0..<1200 {
            engine.update(dt: 1.0 / 60.0)
            if engine.wave == 4 { break }
        }

        XCTAssertEqual(engine.wave, 4)
        // (26 * 5 + 6 * 100) * 2 = (130 + 600) * 2 = 1460
        XCTAssertEqual(engine.score, 1460)
        // All 3 silos refilled to 10
        XCTAssertTrue(engine.silos.allSatisfy { $0.alive && $0.ammo == 10 })
    }

    func testAllCitiesDestroyedTriggersFastForwardDoomAndGameOverBlast() {
        let (store, dir) = makeTempScoreStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        let engine = GameEngine(highScoreStore: store)
        startActiveWave(engine)
        engine.clearWaveSpawnsForTesting()

        // Leave 1 enemy ICBM high in the sky, destroy all 6 cities
        engine.spawnTestEnemyICBM(origin: Vec2(500, 100), target: Vec2(500, 660), speed: 60.0)
        for i in 0..<6 {
            engine.destroyCityForTesting(index: i)
        }

        engine.update(dt: 1.0 / 60.0)
        XCTAssertEqual(engine.phase, .fastForwardDoom)

        var sawGameOverBlast = false
        for _ in 0..<600 {
            engine.update(dt: 1.0 / 60.0)
            if case .gameOverBlast = engine.phase {
                sawGameOverBlast = true
                break
            }
        }
        XCTAssertTrue(sawGameOverBlast)
    }

    func testHighScoreStorePersistsSortsAndCapsAtEight() {
        let (store, dir) = makeTempScoreStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        store.record(initials: "AAA", score: 25_000, wave: 11)
        store.record(initials: "BBB", score: 30_000, wave: 12)
        store.record(initials: "ccc", score: 1_000, wave: 1)

        XCTAssertEqual(store.entries.count, HighScoreStore.maxEntries)
        XCTAssertEqual(store.entries[0].initials, "BBB")
        XCTAssertEqual(store.entries[0].score, 30_000)
        XCTAssertEqual(store.entries[1].initials, "AAA")

        // Reload from disk into a fresh HighScoreStore instance
        let reloaded = HighScoreStore(fileURL: store.fileURL)
        XCTAssertEqual(reloaded.entries.count, HighScoreStore.maxEntries)
        XCTAssertEqual(reloaded.entries[0].initials, "BBB")
        XCTAssertEqual(reloaded.entries[0].score, 30_000)
        XCTAssertEqual(reloaded.topScore, 30_000)
    }
}
