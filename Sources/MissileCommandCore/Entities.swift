import Foundation

public struct Silo: Equatable, Sendable {
    public let slot: SiloSlot
    public let position: Vec2
    public var ammo: Int
    public var alive: Bool
    public var lowFlashTimer: Double

    public var speed: Double { slot.launchSpeed }
    public var isOperational: Bool { alive && ammo > 0 }
    public var isLowAmmo: Bool { alive && ammo > 0 && ammo <= 3 }

    public init(slot: SiloSlot, ammo: Int = 10, alive: Bool = true) {
        self.slot = slot
        self.position = Vec2(slot.x, Playfield.siloLaunchY)
        self.ammo = ammo
        self.alive = alive
        self.lowFlashTimer = 0
    }
}

public struct City: Equatable, Sendable {
    public let index: Int
    public let position: Vec2
    public var alive: Bool
    public let ruinSeed: Int

    public init(index: Int, alive: Bool = true) {
        self.index = index
        self.position = Vec2(Playfield.cityXs[index], Playfield.cityBaseY)
        self.alive = alive
        self.ruinSeed = (index * 73 + 19) % 17
    }
}

public struct PlayerMissile: Equatable, Sendable {
    public let id: Int
    public let silo: SiloSlot
    public let origin: Vec2
    public let target: Vec2
    public var pos: Vec2
    public let velocity: Vec2
    public let speed: Double
    public let totalDistance: Double
    public var traveled: Double

    public init(id: Int, silo: SiloSlot, origin: Vec2, target: Vec2, speed: Double) {
        self.id = id
        self.silo = silo
        self.origin = origin
        self.target = target
        self.pos = origin
        self.speed = speed
        let delta = target - origin
        self.totalDistance = max(1.0, delta.length)
        self.velocity = (delta / self.totalDistance) * speed
        self.traveled = 0
    }
}

public struct EnemyMissile: Equatable, Sendable {
    public let id: Int
    public let origin: Vec2
    public var pos: Vec2
    public let target: Vec2
    public var velocity: Vec2
    public let speed: Double
    public let canSplit: Bool
    public let splitY: Double
    public var hasSplit: Bool
    public let generation: Int
    public let isAttract: Bool

    public init(
        id: Int,
        origin: Vec2,
        target: Vec2,
        speed: Double,
        canSplit: Bool,
        splitY: Double,
        generation: Int = 0,
        isAttract: Bool = false
    ) {
        self.id = id
        self.origin = origin
        self.pos = origin
        self.target = target
        self.speed = speed
        let dir = (target - origin).normalized()
        self.velocity = dir * speed
        self.canSplit = canSplit
        self.splitY = splitY
        self.hasSplit = false
        self.generation = generation
        self.isAttract = isAttract
    }
}

public struct SmartBomb: Equatable, Sendable {
    public let id: Int
    public var pos: Vec2
    public var target: Vec2
    public var velocity: Vec2
    public let speed: Double
    public var spinAngle: Double
    public var evadeCooldown: Double
    public var trailHistory: [Vec2]

    public init(id: Int, origin: Vec2, target: Vec2, speed: Double) {
        self.id = id
        self.pos = origin
        self.target = target
        self.speed = speed
        self.velocity = (target - origin).normalized() * speed
        self.spinAngle = 0
        self.evadeCooldown = 0
        self.trailHistory = [origin]
    }
}

public struct Flyer: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case bomber
        case satellite
    }

    public let id: Int
    public let kind: Kind
    public var pos: Vec2
    public var vx: Double
    public var dropTimer: Double
    public var dropsRemaining: Int
    public var animPhase: Double

    public var hitRadius: Double {
        kind == .bomber ? 18.0 : 16.0
    }

    public init(
        id: Int,
        kind: Kind,
        pos: Vec2,
        vx: Double,
        dropTimer: Double,
        dropsRemaining: Int
    ) {
        self.id = id
        self.kind = kind
        self.pos = pos
        self.vx = vx
        self.dropTimer = dropTimer
        self.dropsRemaining = dropsRemaining
        self.animPhase = 0
    }
}

public struct Explosion: Equatable, Sendable {
    public let id: Int
    public let pos: Vec2
    public var radius: Double
    public let maxRadius: Double
    public var age: Double
    public let expandDuration: Double
    public let holdDuration: Double
    public let shrinkDuration: Double
    public let isChainReaction: Bool
    public let isBig: Bool

    public var totalDuration: Double {
        expandDuration + holdDuration + shrinkDuration
    }

    public var isFinished: Bool {
        age >= totalDuration
    }

    public var normalizedLife: Double {
        min(1.0, max(0.0, age / totalDuration))
    }

    public init(
        id: Int,
        pos: Vec2,
        maxRadius: Double = 48.0,
        expandDuration: Double = 0.85,
        holdDuration: Double = 0.15,
        shrinkDuration: Double = 0.65,
        isChainReaction: Bool = false,
        isBig: Bool = false
    ) {
        self.id = id
        self.pos = pos
        self.radius = 3.0
        self.maxRadius = maxRadius
        self.age = 0
        self.expandDuration = expandDuration
        self.holdDuration = holdDuration
        self.shrinkDuration = shrinkDuration
        self.isChainReaction = isChainReaction
        self.isBig = isBig
    }
}

public struct SparkParticle: Equatable, Sendable {
    public var pos: Vec2
    public var vel: Vec2
    public var age: Double
    public let lifetime: Double
    public let color: ColorRGBA
    public let size: Double

    public var isFinished: Bool { age >= lifetime }

    public init(pos: Vec2, vel: Vec2, lifetime: Double, color: ColorRGBA, size: Double = 2.5) {
        self.pos = pos
        self.vel = vel
        self.age = 0
        self.lifetime = lifetime
        self.color = color
        self.size = size
    }
}
