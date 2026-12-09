import Foundation

public final class GameEngine {
    public private(set) var phase: GamePhase = .title
    public private(set) var wave: Int = 1
    public private(set) var score: Int = 0
    public private(set) var highScore: Int = 0
    public private(set) var bonusCitiesBanked: Int = 0
    public private(set) var nextBonusCityScore: Int = ScoringRules.bonusCityInterval

    public private(set) var silos: [Silo]
    public private(set) var cities: [City]
    public private(set) var playerMissiles: [PlayerMissile] = []
    public private(set) var enemyMissiles: [EnemyMissile] = []
    public private(set) var smartBombs: [SmartBomb] = []
    public private(set) var flyers: [Flyer] = []
    public private(set) var explosions: [Explosion] = []
    public private(set) var sparks: [SparkParticle] = []

    public var crosshair: Vec2 = Vec2(Playfield.width * 0.5, Playfield.height * 0.45)
    public private(set) var screenShake: Double = 0
    public private(set) var cityHitFlash: Double = 0
    public private(set) var bonusCityFlashTimer: Double = 0
    public var isPaused: Bool = false

    public private(set) var attractTime: Double = 0
    public private(set) var waveConfig: WaveConfig = WaveConfig.config(forWave: 1)

    public let highScoreStore: HighScoreStore

    // Internal spawning state for the current wave
    private var icbmsRemainingToSpawn: Int = 0
    private var flyersRemainingToSpawn: Int = 0
    private var smartBombsRemainingToSpawn: Int = 0
    private var icbmSpawnTimer: Double = 0
    private var flyerSpawnTimer: Double = 0
    private var smartBombSpawnTimer: Double = 0
    private var attractSpawnTimer: Double = 0.4
    private var gameOverDoomBlastTimer: Double = 0
    private var nextEntityId: Int = 1

    private var pendingSoundEvents: [GameSoundEvent] = []
    private var pendingHapticEvents: [HapticEvent] = []
    private var smartBombAlertCooldown: Double = 0

    public var currentMultiplier: Int {
        WaveConfig.multiplier(forWave: wave)
    }

    public var currentPalette: ArcadePalette {
        ArcadePalettes.palette(forWave: wave)
    }

    public var aliveCityCount: Int {
        cities.reduce(0) { $0 + ($1.alive ? 1 : 0) }
    }

    public var hasActiveFlyer: Bool {
        !flyers.isEmpty
    }

    public var flyerPan: Float {
        guard let first = flyers.first else { return 0 }
        return Float((first.pos.x / Playfield.width) * 2.0 - 1.0)
    }

    public var hasActiveSmartBomb: Bool {
        !smartBombs.isEmpty
    }

    public var smartBombPan: Float {
        guard let first = smartBombs.first else { return 0 }
        return Float((first.pos.x / Playfield.width) * 2.0 - 1.0)
    }

    public init(highScoreStore: HighScoreStore = HighScoreStore()) {
        self.highScoreStore = highScoreStore
        self.highScore = highScoreStore.topScore
        self.silos = SiloSlot.allCases.map { Silo(slot: $0) }
        self.cities = (0..<6).map { City(index: $0) }
    }

    public func drainSoundEvents() -> [GameSoundEvent] {
        let events = pendingSoundEvents
        pendingSoundEvents.removeAll(keepingCapacity: true)
        return events
    }

    public func drainHapticEvents() -> [HapticEvent] {
        let events = pendingHapticEvents
        pendingHapticEvents.removeAll(keepingCapacity: true)
        return events
    }

    public func startNewGame() {
        wave = 1
        score = 0
        bonusCitiesBanked = 0
        nextBonusCityScore = ScoringRules.bonusCityInterval
        cities = (0..<6).map { City(index: $0, alive: true) }
        isPaused = false
        screenShake = 0
        cityHitFlash = 0
        bonusCityFlashTimer = 0
        clearActiveEntities()
        beginWave(wave)
    }

    public func returnToTitle() {
        isPaused = false
        clearActiveEntities()
        cities = (0..<6).map { City(index: $0, alive: true) }
        silos = SiloSlot.allCases.map { Silo(slot: $0, ammo: 10, alive: true) }
        wave = 1
        waveConfig = WaveConfig.config(forWave: 1)
        phase = .title
    }

    /// Ends the game early (F11): on to the initials if the score makes the table, otherwise back to the title.
    public func abandonGame() {
        if case .title = phase { return }
        if case .highScoreEntry = phase { return }
        isPaused = false
        clearActiveEntities()
        if highScoreStore.qualifies(score: score) {
            phase = .highScoreEntry(HighScoreEntryState(score: score, wave: wave))
        } else {
            returnToTitle()
        }
    }

    public func togglePause() {
        switch phase {
        case .playing, .waveIntro, .fastForwardDoom, .waveClearDelay, .bonusTally:
            isPaused.toggle()
        default:
            break
        }
    }

    public func setCrosshair(logicalPos: Vec2) {
        crosshair = Vec2(
            min(Playfield.width - Playfield.crosshairMarginX, max(Playfield.crosshairMarginX, logicalPos.x)),
            min(Playfield.crosshairMaxY, max(Playfield.crosshairMinY, logicalPos.y))
        )
    }

    public func moveCrosshair(delta: Vec2) {
        setCrosshair(logicalPos: crosshair + delta)
    }

    @discardableResult
    public func fireNearest() -> SiloSlot? {
        guard case .playing = phase, !isPaused else { return nil }
        let candidates = silos.filter { $0.isOperational }
        guard !candidates.isEmpty else {
            pendingSoundEvents.append(.emptySilo)
            return nil
        }

        // Choose closest horizontal distance, breaking ties in favor of faster Delta or nearest position.
        let chosen = candidates.min { lhs, rhs in
            let dl = lhs.position.distance(to: crosshair)
            let dr = rhs.position.distance(to: crosshair)
            if abs(dl - dr) > 8.0 {
                return dl < dr
            }
            return lhs.slot == .center
        }!

        return fire(silo: chosen.slot) ? chosen.slot : nil
    }

    @discardableResult
    public func fire(silo slot: SiloSlot) -> Bool {
        guard case .playing = phase, !isPaused else { return false }
        let index = slot.rawValue
        guard silos.indices.contains(index) else { return false }
        guard silos[index].isOperational else {
            pendingSoundEvents.append(.emptySilo)
            return false
        }

        silos[index].ammo -= 1
        let remaining = silos[index].ammo
        let origin = silos[index].position
        let target = crosshair
        let missile = PlayerMissile(
            id: allocateId(),
            silo: slot,
            origin: origin,
            target: target,
            speed: silos[index].speed
        )
        playerMissiles.append(missile)

        let pan = Float((origin.x / Playfield.width) * 2.0 - 1.0)
        pendingSoundEvents.append(.siloLaunch(slot, pan))
        pendingHapticEvents.append(.launch(slot))

        if remaining == 3 {
            pendingSoundEvents.append(.lowAmmo)
        }
        return true
    }

    // MARK: - High Score Entry Navigation

    public func highScoreMoveChar(delta: Int) {
        guard case .highScoreEntry(var state) = phase else { return }
        let count = HighScoreEntryState.alphabet.count
        let current = state.letters[state.activeSlot]
        state.letters[state.activeSlot] = ((current + delta) % count + count) % count
        phase = .highScoreEntry(state)
    }

    public func highScoreNextSlot() {
        guard case .highScoreEntry(var state) = phase else { return }
        if state.activeSlot < 2 {
            state.activeSlot += 1
            phase = .highScoreEntry(state)
        } else {
            highScoreCommit()
        }
    }

    public func highScorePrevSlot() {
        guard case .highScoreEntry(var state) = phase else { return }
        if state.activeSlot > 0 {
            state.activeSlot -= 1
            phase = .highScoreEntry(state)
        }
    }

    public func highScoreTypeChar(_ char: Character) {
        guard case .highScoreEntry(var state) = phase else { return }
        let upper = Character(String(char).uppercased())
        if let idx = HighScoreEntryState.alphabet.firstIndex(of: upper) {
            state.letters[state.activeSlot] = idx
            if state.activeSlot < 2 {
                state.activeSlot += 1
            }
            phase = .highScoreEntry(state)
        }
    }

    public func highScoreBackspace() {
        guard case .highScoreEntry(var state) = phase else { return }
        if state.activeSlot > 0 {
            state.activeSlot -= 1
        }
        state.letters[state.activeSlot] = 0
        phase = .highScoreEntry(state)
    }

    public func highScoreCommit() {
        guard case .highScoreEntry(let state) = phase else { return }
        highScoreStore.record(initials: state.initialsString, score: state.score, wave: state.wave)
        highScore = max(highScore, highScoreStore.topScore)
        phase = .gameOverScreen
    }

    // MARK: - Main Simulation Tick

    public func update(dt rawDt: Double) {
        let dt = min(0.05, max(0.0, rawDt))
        if isPaused { return }

        screenShake = max(0, screenShake - dt * 26.0)
        cityHitFlash = max(0, cityHitFlash - dt * 2.4)
        bonusCityFlashTimer = max(0, bonusCityFlashTimer - dt)
        smartBombAlertCooldown = max(0, smartBombAlertCooldown - dt)

        for idx in silos.indices {
            silos[idx].lowFlashTimer += dt
        }

        switch phase {
        case .title:
            attractTime += dt
            updateAttractMode(dt: dt)

        case .waveIntro(var timer):
            timer -= dt
            updateSparks(dt: dt)
            if timer <= 0 {
                phase = .playing
            } else {
                phase = .waveIntro(timer: timer)
            }

        case .playing:
            updateActivePlay(dt: dt, speedScale: 1.0)

        case .fastForwardDoom:
            updateActivePlay(dt: dt, speedScale: 3.2)

        case .waveClearDelay(var timer):
            timer -= dt
            updateExplosions(dt: dt)
            updateSparks(dt: dt)
            if timer <= 0 {
                startBonusTally()
            } else {
                phase = .waveClearDelay(timer: timer)
            }

        case .bonusTally(var state):
            updateBonusTally(dt: dt, state: &state)
            updateSparks(dt: dt)
            if case .bonusTally = phase {
                // Keep updated state unless transition occurred inside updateBonusTally
                phase = .bonusTally(state)
            }

        case .gameOverBlast(var timer):
            timer -= dt
            gameOverDoomBlastTimer -= dt
            if gameOverDoomBlastTimer <= 0 && timer > 0.6 {
                gameOverDoomBlastTimer = 0.22
                let rx = Double.random(in: 140...(Playfield.width - 140))
                let ry = Double.random(in: 180...540)
                let exp = Explosion(
                    id: allocateId(),
                    pos: Vec2(rx, ry),
                    maxRadius: Double.random(in: 65...115),
                    expandDuration: 0.55,
                    holdDuration: 0.2,
                    shrinkDuration: 0.7,
                    isBig: true
                )
                explosions.append(exp)
                screenShake = max(screenShake, 7.5)
            }
            updateExplosions(dt: dt)
            updateSparks(dt: dt)
            if timer <= 0 {
                if highScoreStore.qualifies(score: score) {
                    phase = .highScoreEntry(HighScoreEntryState(score: score, wave: wave))
                } else {
                    phase = .gameOverScreen
                }
            } else {
                phase = .gameOverBlast(timer: timer)
            }

        case .highScoreEntry, .gameOverScreen:
            updateExplosions(dt: dt)
            updateSparks(dt: dt)
        }
    }

    // MARK: - Testing / Deterministic Inspection Hooks

    public func spawnTestEnemyICBM(origin: Vec2, target: Vec2, speed: Double = 60.0, canSplit: Bool = false, splitY: Double = 300.0) {
        enemyMissiles.append(
            EnemyMissile(
                id: allocateId(),
                origin: origin,
                target: target,
                speed: speed,
                canSplit: canSplit,
                splitY: splitY
            )
        )
    }

    public func spawnTestSmartBomb(origin: Vec2, target: Vec2, speed: Double = 90.0) {
        smartBombs.append(
            SmartBomb(id: allocateId(), origin: origin, target: target, speed: speed)
        )
    }

    public func spawnTestExplosion(pos: Vec2, maxRadius: Double = 48.0) {
        explosions.append(
            Explosion(id: allocateId(), pos: pos, maxRadius: maxRadius)
        )
    }

    public func setTestWave(_ waveNumber: Int) {
        wave = max(1, waveNumber)
        waveConfig = WaveConfig.config(forWave: wave)
    }

    public func clearWaveSpawnsForTesting() {
        icbmsRemainingToSpawn = 0
        flyersRemainingToSpawn = 0
        smartBombsRemainingToSpawn = 0
    }

    public func addPointsForTesting(_ pts: Int) {
        addPoints(pts)
    }

    public func destroyCityForTesting(index: Int) {
        guard cities.indices.contains(index) else { return }
        cities[index].alive = false
    }

    public func destroySiloForTesting(slot: SiloSlot) {
        silos[slot.rawValue].alive = false
        silos[slot.rawValue].ammo = 0
    }

    public func setSiloAmmoForTesting(slot: SiloSlot, ammo: Int) {
        silos[slot.rawValue].ammo = max(0, min(10, ammo))
    }

    // MARK: - Private Simulation Helpers

    private func allocateId() -> Int {
        defer { nextEntityId += 1 }
        return nextEntityId
    }

    private func clearActiveEntities() {
        playerMissiles.removeAll()
        enemyMissiles.removeAll()
        smartBombs.removeAll()
        flyers.removeAll()
        explosions.removeAll()
        sparks.removeAll()
    }

    private func beginWave(_ waveNumber: Int) {
        wave = waveNumber
        waveConfig = WaveConfig.config(forWave: waveNumber)
        silos = SiloSlot.allCases.map { Silo(slot: $0, ammo: 10, alive: true) }
        playerMissiles.removeAll()
        enemyMissiles.removeAll()
        smartBombs.removeAll()
        flyers.removeAll()
        explosions.removeAll()

        icbmsRemainingToSpawn = waveConfig.totalICBMs
        flyersRemainingToSpawn = waveConfig.flyerCount
        smartBombsRemainingToSpawn = waveConfig.smartBombCount
        icbmSpawnTimer = 0.65
        flyerSpawnTimer = Double.random(in: 4.5...7.5)
        smartBombSpawnTimer = Double.random(in: 3.5...6.5)

        phase = .waveIntro(timer: 1.9)
        pendingSoundEvents.append(.waveStart)
    }

    private func updateAttractMode(dt: Double) {
        attractSpawnTimer -= dt
        if attractSpawnTimer <= 0 && enemyMissiles.count < 6 {
            attractSpawnTimer = Double.random(in: 0.45...0.95)
            let origin = Vec2(Double.random(in: 80...(Playfield.width - 80)), Playfield.hudBottom)
            let target = Vec2(Double.random(in: 120...(Playfield.width - 120)), Playfield.groundY - 40)
            enemyMissiles.append(
                EnemyMissile(
                    id: allocateId(),
                    origin: origin,
                    target: target,
                    speed: Double.random(in: 75...130),
                    canSplit: false,
                    splitY: 0,
                    isAttract: true
                )
            )
        }

        for idx in enemyMissiles.indices.reversed() {
            enemyMissiles[idx].pos = enemyMissiles[idx].pos + enemyMissiles[idx].velocity * dt
            if enemyMissiles[idx].pos.y >= enemyMissiles[idx].target.y || Int.random(in: 0..<180) == 0 && enemyMissiles[idx].pos.y > 220 {
                let p = enemyMissiles[idx].pos
                enemyMissiles.remove(at: idx)
                explosions.append(Explosion(id: allocateId(), pos: p, maxRadius: Double.random(in: 34...52)))
            }
        }

        updateExplosions(dt: dt)
        updateSparks(dt: dt)
    }

    private func updateActivePlay(dt rawDt: Double, speedScale: Double) {
        let dt = rawDt * speedScale

        // 1. Spawning (only in .playing, not in .fastForwardDoom)
        if case .playing = phase {
            updateSpawners(dt: dt)
        }

        // 2. Player ABMs
        for idx in playerMissiles.indices.reversed() {
            let step = playerMissiles[idx].speed * dt
            playerMissiles[idx].traveled += step
            if playerMissiles[idx].traveled >= playerMissiles[idx].totalDistance {
                let target = playerMissiles[idx].target
                playerMissiles.remove(at: idx)
                spawnExplosion(at: target, maxRadius: 48.0, isChainReaction: false, isBig: false)
            } else {
                playerMissiles[idx].pos = playerMissiles[idx].pos + playerMissiles[idx].velocity * dt
            }
        }

        // 3. Enemy ICBMs & MIRV splits
        var newSplitChildren: [EnemyMissile] = []
        for idx in enemyMissiles.indices.reversed() {
            enemyMissiles[idx].pos = enemyMissiles[idx].pos + enemyMissiles[idx].velocity * dt
            let missile = enemyMissiles[idx]

            // MIRV split check
            if missile.canSplit && !missile.hasSplit && missile.pos.y >= missile.splitY {
                enemyMissiles[idx].hasSplit = true
                let childCount = Int.random(in: 2...waveConfig.maxSplitChildren)
                for _ in 0..<childCount {
                    if let target = pickEnemyTarget() {
                        let child = EnemyMissile(
                            id: allocateId(),
                            origin: missile.pos,
                            target: target,
                            speed: missile.speed * Double.random(in: 0.96...1.08),
                            canSplit: false,
                            splitY: 0,
                            generation: missile.generation + 1
                        )
                        newSplitChildren.append(child)
                    }
                }
            }

            // Ground / Target impact check
            if missile.pos.y >= missile.target.y - 2.0 {
                let impactPos = missile.target
                enemyMissiles.remove(at: idx)
                handleEnemyImpact(at: impactPos)
            }
        }
        if !newSplitChildren.isEmpty {
            enemyMissiles.append(contentsOf: newSplitChildren)
        }

        // 4. Smart Bombs (with active explosion evasion AI)
        updateSmartBombs(dt: dt)

        // 5. Flyers (Bombers & Killer Satellites)
        updateFlyers(dt: dt)

        // 6. Explosions & Collisions
        updateExplosions(dt: dt)
        checkExplosionCollisions()

        // 7. Sparks
        updateSparks(dt: dt)

        // 8. Check all cities destroyed -> Fast-Forward Doom!
        if case .playing = phase, aliveCityCount == 0 {
            icbmsRemainingToSpawn = 0
            flyersRemainingToSpawn = 0
            smartBombsRemainingToSpawn = 0
            if hasRemainingThreats {
                phase = .fastForwardDoom
            } else {
                enterGameOverBlast()
            }
        }

        // 9. Check end of wave / end of doom
        if case .fastForwardDoom = phase {
            if !hasRemainingThreats && explosions.isEmpty {
                enterGameOverBlast()
            }
        } else if case .playing = phase {
            if icbmsRemainingToSpawn == 0 && flyersRemainingToSpawn == 0 && smartBombsRemainingToSpawn == 0 && !hasRemainingThreats && playerMissiles.isEmpty {
                phase = .waveClearDelay(timer: 0.75)
            }
        }
    }

    private var hasRemainingThreats: Bool {
        !enemyMissiles.isEmpty || !smartBombs.isEmpty || !flyers.isEmpty
    }

    private func updateSpawners(dt: Double) {
        // ICBMs
        icbmSpawnTimer -= dt
        let activeEnemies = enemyMissiles.count + smartBombs.count
        if icbmsRemainingToSpawn > 0 && icbmSpawnTimer <= 0 && activeEnemies < waveConfig.maxSimultaneousEnemies {
            let maxBatch = min(icbmsRemainingToSpawn, max(1, waveConfig.maxSimultaneousEnemies - activeEnemies))
            let salvo = Int.random(in: min(waveConfig.salvoMin, maxBatch)...min(waveConfig.salvoMax, maxBatch))
            for _ in 0..<salvo {
                spawnICBM()
                icbmsRemainingToSpawn -= 1
            }
            icbmSpawnTimer = waveConfig.spawnInterval * Double.random(in: 0.75...1.25)
        }

        // Flyers (Bombers / Satellites)
        if flyersRemainingToSpawn > 0 {
            flyerSpawnTimer -= dt
            if flyerSpawnTimer <= 0 && flyers.count < 2 {
                spawnFlyer()
                flyersRemainingToSpawn -= 1
                flyerSpawnTimer = Double.random(in: 6.0...10.5)
            }
        }

        // Smart Bombs
        if smartBombsRemainingToSpawn > 0 {
            smartBombSpawnTimer -= dt
            if smartBombSpawnTimer <= 0 && activeEnemies < waveConfig.maxSimultaneousEnemies + 2 {
                spawnSmartBomb()
                smartBombsRemainingToSpawn -= 1
                smartBombSpawnTimer = Double.random(in: 3.0...5.5)
            }
        }
    }

    private func spawnICBM() {
        guard let target = pickEnemyTarget() else { return }
        let origin = Vec2(Double.random(in: 40...(Playfield.width - 40)), Playfield.hudBottom)
        let canSplit = Double.random(in: 0...1) < waveConfig.mirvSplitChance
        let splitY = Double.random(in: 170...370)
        let speed = waveConfig.icbmSpeed * Double.random(in: 0.92...1.12)
        enemyMissiles.append(
            EnemyMissile(
                id: allocateId(),
                origin: origin,
                target: target,
                speed: speed,
                canSplit: canSplit,
                splitY: splitY
            )
        )
    }

    private func spawnSmartBomb() {
        guard let target = pickEnemyTarget() else { return }
        let origin = Vec2(Double.random(in: 60...(Playfield.width - 60)), Playfield.hudBottom)
        smartBombs.append(
            SmartBomb(id: allocateId(), origin: origin, target: target, speed: waveConfig.smartBombSpeed)
        )
        if smartBombAlertCooldown <= 0 {
            pendingSoundEvents.append(.smartBombAlert)
            smartBombAlertCooldown = 2.0
        }
    }

    private func spawnFlyer() {
        let fromLeft = Bool.random()
        let kind: Flyer.Kind = (wave >= 4 && Bool.random()) ? .satellite : .bomber
        let y: Double = kind == .satellite ? Double.random(in: 135...240) : Double.random(in: 185...340)
        let startX: Double = fromLeft ? -26.0 : Playfield.width + 26.0
        let speed = kind == .satellite ? Double.random(in: 95...125) : Double.random(in: 72...96)
        let vx = fromLeft ? speed : -speed
        let drops = Int.random(in: 2...4)
        flyers.append(
            Flyer(
                id: allocateId(),
                kind: kind,
                pos: Vec2(startX, y),
                vx: vx,
                dropTimer: Double.random(in: 1.4...2.6),
                dropsRemaining: drops
            )
        )
    }

    private func pickEnemyTarget() -> Vec2? {
        var targets: [Vec2] = []
        for city in cities where city.alive {
            // Weight cities slightly higher as in arcade Missile Command
            targets.append(city.position - Vec2(0, 8))
            targets.append(city.position - Vec2(0, 8))
        }
        for silo in silos where silo.alive {
            targets.append(silo.position)
        }
        if targets.isEmpty {
            return Vec2(Double.random(in: 120...(Playfield.width - 120)), Playfield.groundY)
        }
        return targets.randomElement()
    }

    private func updateSmartBombs(dt: Double) {
        for idx in smartBombs.indices.reversed() {
            smartBombs[idx].spinAngle += dt * 7.5
            smartBombs[idx].evadeCooldown = max(0, smartBombs[idx].evadeCooldown - dt)

            let pos = smartBombs[idx].pos
            let toTarget = (smartBombs[idx].target - pos).normalized()
            var steer = toTarget

            // Evasion AI: actively dodge nearby active explosions
            var avoidance = Vec2.zero
            for exp in explosions {
                let away = pos - exp.pos
                let dist = away.length
                let dangerRadius = exp.radius + 58.0
                if dist < dangerRadius && dist > 1e-4 {
                    let weight = pow(1.0 - (dist / dangerRadius), 1.35) * 2.8
                    // Combine radial push + lateral tangent so it slices cleanly around blast spheres
                    let radial = away / dist
                    let tangent = Vec2(-radial.y, radial.x)
                    let sideSign: Double = (pos.x < exp.pos.x) ? -1.0 : 1.0
                    let sideBias = tangent * (radial.y < 0 ? sideSign : -sideSign)
                    avoidance = avoidance + (radial * 1.4 + sideBias * 0.9 + Vec2(0, -0.35)) * weight
                }
            }

            if avoidance.lengthSquared > 0.01 {
                steer = (toTarget * 0.55 + avoidance).normalized()
            }

            let speed = smartBombs[idx].speed
            smartBombs[idx].velocity = steer * speed
            smartBombs[idx].pos = pos + smartBombs[idx].velocity * dt

            // Keep within playfield horizontally
            smartBombs[idx].pos.x = min(Playfield.width - 20.0, max(20.0, smartBombs[idx].pos.x))
            smartBombs[idx].pos.y = max(Playfield.hudBottom + 8.0, smartBombs[idx].pos.y)

            // Maintain short glowing wake
            if let last = smartBombs[idx].trailHistory.last {
                if last.distance(to: smartBombs[idx].pos) > 5.0 {
                    smartBombs[idx].trailHistory.append(smartBombs[idx].pos)
                    if smartBombs[idx].trailHistory.count > 10 {
                        smartBombs[idx].trailHistory.removeFirst()
                    }
                }
            }

            if smartBombs[idx].pos.y >= smartBombs[idx].target.y - 2.0 {
                let impact = smartBombs[idx].target
                smartBombs.remove(at: idx)
                handleEnemyImpact(at: impact)
            }
        }
    }

    private func updateFlyers(dt: Double) {
        for idx in flyers.indices.reversed() {
            flyers[idx].pos.x += flyers[idx].vx * dt
            flyers[idx].animPhase += dt * 9.0
            flyers[idx].dropTimer -= dt

            let x = flyers[idx].pos.x
            if flyers[idx].dropsRemaining > 0 && flyers[idx].dropTimer <= 0 && x > 80 && x < Playfield.width - 80 {
                flyers[idx].dropsRemaining -= 1
                flyers[idx].dropTimer = Double.random(in: 1.6...2.8)
                if let target = pickEnemyTarget() {
                    let dropped = EnemyMissile(
                        id: allocateId(),
                        origin: flyers[idx].pos + Vec2(0, 10),
                        target: target,
                        speed: waveConfig.icbmSpeed * 1.05,
                        canSplit: wave >= 3 && Double.random(in: 0...1) < 0.35,
                        splitY: flyers[idx].pos.y + Double.random(in: 90...160)
                    )
                    enemyMissiles.append(dropped)
                }
            }

            if flyers[idx].pos.x < -60 || flyers[idx].pos.x > Playfield.width + 60 {
                flyers.remove(at: idx)
            }
        }
    }

    private func updateExplosions(dt: Double) {
        for idx in explosions.indices.reversed() {
            explosions[idx].age += dt
            let e = explosions[idx]
            if e.age >= e.totalDuration {
                explosions.remove(at: idx)
                continue
            }

            let radius: Double
            if e.age < e.expandDuration {
                let t = e.age / e.expandDuration
                // Fast initial punch, smooth deceleration at rim
                let eased = 1.0 - pow(1.0 - t, 2.0)
                radius = 4.0 + (e.maxRadius - 4.0) * eased
            } else if e.age < e.expandDuration + e.holdDuration {
                radius = e.maxRadius
            } else {
                let shrinkAge = e.age - (e.expandDuration + e.holdDuration)
                let t = min(1.0, shrinkAge / e.shrinkDuration)
                radius = max(0.0, e.maxRadius * (1.0 - t * t))
            }
            explosions[idx].radius = radius
        }
    }

    private func checkExplosionCollisions() {
        var newChainExplosions: [Vec2] = []

        // Check Enemy ICBMs
        for idx in enemyMissiles.indices.reversed() {
            let pos = enemyMissiles[idx].pos
            if explosions.contains(where: { $0.pos.distance(to: pos) <= $0.radius }) {
                enemyMissiles.remove(at: idx)
                addPoints(ScoringRules.icbmPoints * currentMultiplier)
                newChainExplosions.append(pos)
                emitSparks(at: pos, count: 10, color: currentPalette.explosionCycle[1])
            }
        }

        // Check Smart Bombs
        for idx in smartBombs.indices.reversed() {
            let pos = smartBombs[idx].pos
            if explosions.contains(where: { $0.pos.distance(to: pos) <= max(4.0, $0.radius - 4.0) }) {
                smartBombs.remove(at: idx)
                addPoints(ScoringRules.smartBombPoints * currentMultiplier)
                newChainExplosions.append(pos)
                emitSparks(at: pos, count: 16, color: ColorRGBA(hex: 0x3EF7FF))
            }
        }

        // Check Flyers
        for idx in flyers.indices.reversed() {
            let flyer = flyers[idx]
            if explosions.contains(where: { $0.pos.distance(to: flyer.pos) <= $0.radius + flyer.hitRadius }) {
                flyers.remove(at: idx)
                addPoints(ScoringRules.flyerPoints * currentMultiplier)
                newChainExplosions.append(flyer.pos)
                emitSparks(at: flyer.pos, count: 22, color: currentPalette.hudAccent)
            }
        }

        for pos in newChainExplosions {
            spawnExplosion(at: pos, maxRadius: 42.0, isChainReaction: true, isBig: false)
        }
    }

    private func handleEnemyImpact(at pos: Vec2) {
        var hitCity = false
        var hitSilo = false

        // Check Cities
        for idx in cities.indices where cities[idx].alive {
            if abs(cities[idx].position.x - pos.x) < 36.0 {
                cities[idx].alive = false
                hitCity = true
                let pan = Float((cities[idx].position.x / Playfield.width) * 2.0 - 1.0)
                pendingSoundEvents.append(.cityDestroyed(x: pan))
                pendingHapticEvents.append(.cityHit)
                cityHitFlash = 0.85
                screenShake = max(screenShake, 11.0)
                emitSparks(at: cities[idx].position - Vec2(0, 12), count: 32, color: currentPalette.explosionCycle[2])
            }
        }

        // Check Silos
        for idx in silos.indices where silos[idx].alive {
            if abs(silos[idx].position.x - pos.x) < 38.0 {
                silos[idx].alive = false
                silos[idx].ammo = 0
                hitSilo = true
                let pan = Float((silos[idx].position.x / Playfield.width) * 2.0 - 1.0)
                pendingSoundEvents.append(.siloDestroyed(x: pan))
                pendingHapticEvents.append(.explosion(intensity: 0.9))
                screenShake = max(screenShake, 8.5)
                emitSparks(at: silos[idx].position, count: 24, color: currentPalette.groundHighlight)
            }
        }

        let maxRadius = (hitCity || hitSilo) ? 62.0 : 42.0
        spawnExplosion(at: pos, maxRadius: maxRadius, isChainReaction: false, isBig: hitCity || hitSilo)
    }

    private func spawnExplosion(at pos: Vec2, maxRadius: Double, isChainReaction: Bool, isBig: Bool) {
        explosions.append(
            Explosion(
                id: allocateId(),
                pos: pos,
                maxRadius: maxRadius,
                isChainReaction: isChainReaction,
                isBig: isBig
            )
        )
        let pan = Float((pos.x / Playfield.width) * 2.0 - 1.0)
        let intensity: Float = isBig ? 1.0 : (isChainReaction ? 0.55 : 0.72)
        pendingSoundEvents.append(.explosion(intensity: intensity, x: pan))
        if !isChainReaction {
            pendingHapticEvents.append(.explosion(intensity: intensity))
        }
    }

    private func emitSparks(at pos: Vec2, count: Int, color: ColorRGBA) {
        for _ in 0..<count {
            let angle = Double.random(in: 0...(2.0 * .pi))
            let speed = Double.random(in: 55...230)
            let vel = Vec2(cos(angle) * speed, sin(angle) * speed - 35.0)
            sparks.append(
                SparkParticle(
                    pos: pos,
                    vel: vel,
                    lifetime: Double.random(in: 0.25...0.6),
                    color: color,
                    size: Double.random(in: 2.0...3.8)
                )
            )
        }
    }

    private func updateSparks(dt: Double) {
        for idx in sparks.indices.reversed() {
            sparks[idx].age += dt
            if sparks[idx].isFinished {
                sparks.remove(at: idx)
                continue
            }
            sparks[idx].vel.y += 160.0 * dt
            sparks[idx].pos = sparks[idx].pos + sparks[idx].vel * dt
        }
    }

    private func addPoints(_ pts: Int) {
        guard pts > 0 else { return }
        score += pts
        if score > highScore {
            highScore = score
        }
        while score >= nextBonusCityScore {
            bonusCitiesBanked += 1
            nextBonusCityScore += ScoringRules.bonusCityInterval
            bonusCityFlashTimer = 2.4
            pendingSoundEvents.append(.bonusCityAwarded)
        }
    }

    private func startBonusTally() {
        let totalAmmo = silos.reduce(0) { $0 + ($1.alive ? $1.ammo : 0) }
        let aliveIndices = cities.filter(\.alive).map(\.index)
        let tally = BonusTallyState(remainingMissilesTotal: totalAmmo, survivingCityIndices: aliveIndices)
        phase = .bonusTally(tally)
    }

    private func updateBonusTally(dt: Double, state: inout BonusTallyState) {
        state.stepTimer -= dt
        if state.stepTimer > 0 { return }

        switch state.phase {
        case .countingMissiles:
            if state.missilesCounted < state.remainingMissilesTotal {
                state.missilesCounted += 1
                // Consume one visual missile from first operational silo
                if let sIdx = silos.firstIndex(where: { $0.alive && $0.ammo > 0 }) {
                    silos[sIdx].ammo -= 1
                }
                let pts = ScoringRules.unusedMissilePoints * currentMultiplier
                state.missilePointsAdded += pts
                addPoints(pts)
                pendingSoundEvents.append(.bonusMissileTick(state.missilesCounted))
                state.stepTimer = 0.055
            } else {
                state.phase = state.survivingCitiesTotal > 0 ? .pauseBetween : .donePause
                state.stepTimer = 0.28
            }

        case .pauseBetween:
            state.phase = .countingCities
            state.stepTimer = 0.14

        case .countingCities:
            if state.citiesCounted < state.survivingCitiesTotal {
                state.citiesCounted += 1
                let pts = ScoringRules.survivingCityPoints * currentMultiplier
                state.cityPointsAdded += pts
                addPoints(pts)
                pendingSoundEvents.append(.bonusCityTick(state.citiesCounted))
                state.stepTimer = 0.24
            } else if bonusCitiesBanked > 0, let deadIdx = cities.firstIndex(where: { !$0.alive }) {
                cities[deadIdx].alive = true
                bonusCitiesBanked -= 1
                state.bonusCityRestoredIndex = deadIdx
                pendingSoundEvents.append(.bonusCityAwarded)
                emitSparks(at: cities[deadIdx].position - Vec2(0, 14), count: 28, color: currentPalette.cityPrimary)
                state.phase = .bonusCityBanner
                state.stepTimer = 1.25
            } else {
                state.phase = .donePause
                state.stepTimer = 0.85
            }

        case .bonusCityBanner:
            state.phase = .donePause
            state.stepTimer = 0.45

        case .donePause:
            beginWave(wave + 1)
        }
    }

    private func enterGameOverBlast() {
        phase = .gameOverBlast(timer: 2.3)
        gameOverDoomBlastTimer = 0
        pendingSoundEvents.append(.gameOverBlast)
        pendingHapticEvents.append(.gameOver)
        let centerBlast = Explosion(
            id: allocateId(),
            pos: Vec2(Playfield.width * 0.5, Playfield.height * 0.46),
            maxRadius: 185.0,
            expandDuration: 0.7,
            holdDuration: 0.45,
            shrinkDuration: 1.0,
            isBig: true
        )
        explosions.append(centerBlast)
        screenShake = 14.0
    }
}
