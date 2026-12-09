// Ship.swift — the runtime state of a starship: hull, shields, systems,
// power distribution, weapons and helm.

import Foundation

typealias ShipID = Int

enum Team: Int {
    case allied = 0     // the player's side
    case hostile = 1
    case neutral = 2    // surrendered or non-combatant
}

enum SystemKind {
    case reactor, engines, shieldGenerator, sensors, jumpDrive, shroud, weapon
}

struct Subsystem {
    var kind: SystemKind
    var name: String
    var health: Double = 100
    var location: Facing? = nil
    var weaponIndex: Int? = nil

    var fraction: Double { max(0, health) / 100 }
    var isOffline: Bool { health < 20 }
}

/// What the gunners aim for once the target has been scanned.
enum SubsystemTarget: Int, CaseIterable {
    case hull, weapons, engines, shields, reactor, sensors

    var label: String { ["HULL", "WEAPONS", "ENGINES", "SHIELDS", "REACTOR", "SENSORS"][rawValue] }

    func matches(_ k: SystemKind) -> Bool {
        switch self {
        case .hull: return false
        case .weapons: return k == .weapon
        case .engines: return k == .engines || k == .jumpDrive
        case .shields: return k == .shieldGenerator
        case .reactor: return k == .reactor
        case .sensors: return k == .sensors || k == .shroud
        }
    }
}

enum PowerChannel: Int, CaseIterable {
    case engines = 0, weapons, shields, systems

    var label: String { ["ENG", "WEP", "SHD", "SYS"][rawValue] }
    var longName: String { ["Engines", "Weapons", "Shields", "Systems"][rawValue] }
}

enum PowerPreset: CaseIterable {
    case balanced, attack, defense, speed

    /// Pips in channel order: engines, weapons, shields, systems.
    var pips: [Int] {
        switch self {
        case .balanced: return [4, 4, 4, 4]
        case .attack: return [3, 7, 4, 2]
        case .defense: return [3, 3, 8, 2]
        case .speed: return [8, 2, 4, 2]
        }
    }

    var label: String {
        switch self {
        case .balanced: return "BAL"
        case .attack: return "ATK"
        case .defense: return "DEF"
        case .speed: return "SPD"
        }
    }
}

enum HelmMode {
    case manual, pursue, orbit
}

enum ShroudState {
    case off, engaging, on, disengaging
}

struct WeaponMount {
    let spec: WeaponSpec
    let label: String
    let angle: Double        // arc centre, radians from the bow
    let arc: Double          // total arc, radians
    let offset: Vec2         // ship-space position, world units
    let systemIndex: Int
    var reload: [Double]     // seconds remaining per tube; 0 means loaded
    var ammo: Int?
    var burstLeft: Int = 0
    var burstTimer: Double = 0
    var burstTargetID: ShipID? = nil
    var burstSubsystem: SubsystemTarget = .hull

    var hasAmmo: Bool { (ammo ?? 1) > 0 }
    var readyTubes: Int { reload.filter { $0 <= 0 }.count }
    var isReady: Bool { readyTubes > 0 && hasAmmo && burstLeft == 0 }

    /// 0…1 progress of the most-loaded tube.
    var chargeFraction: Double {
        let best = reload.min() ?? 0
        return clamp(1 - best / max(0.01, spec.cooldown), 0, 1)
    }
}

enum Doctrine {
    case line       // Compact: hold beam range, circle the target, rotate shields
    case joust      // Kharsk: prow-first attack runs, break away, come about
    case ambush     // Veyl: stalk under the shroud, strike from astern, fade
    case kite       // Corsairs: stand off at missile range
    case escort     // stay with a ward and engage threats near it
    case freighter  // follow waypoints, avoid trouble
    case station    // immobile
    case drone      // wander for target practice
}

enum AIMode {
    case engage, retreat, ram, idle
}

struct AIState {
    var doctrine: Doctrine
    var mode: AIMode = .engage
    var thinkTimer: Double = 0
    var phase: Int = 0
    var phaseTimer: Double = 0
    var breakHeading: Double = 0
    var guardID: ShipID? = nil
    var waypoints: [Vec2] = []
    var preferTargets: Set<String> = []
    var retreatAt: Double = 0.2
    var torpedoTimer: Double = 0
    var flipTimer: Double = 10
    var homePosition: Vec2? = nil
    var ramAttempted = false
    var ejectsCore = true
    var ejectAt: Double = 6
    var lastPreset: PowerPreset? = nil
    var ambushReady = false
    var lockedTarget = false   // scenario pinned the target

    init(doctrine: Doctrine) {
        self.doctrine = doctrine
    }
}

struct ShipStats {
    var shotsFired = 0
    var hits = 0
    var damageDealt: Double = 0
    var damageTaken: Double = 0
    var torpedoesFired = 0
    var kills = 0
}

final class Ship {
    let id: ShipID
    let cls: ShipClass
    var name: String
    var team: Team
    var isPlayer = false
    var autopilot = false

    // Kinematics
    var position: Vec2
    var velocity = Vec2.zero
    var heading: Double
    var speed: Double = 0
    var turnRateNow: Double = 0

    // Helm
    var throttle: Double = 0.5
    var desiredHeading: Double
    var helmMode: HelmMode = .manual
    var orbitDirection: Double = 1
    var turnInput: Double = 0
    var evasive = false
    var evasivePhase: Double = 0
    var courseMarker: Vec2? = nil

    // Defence
    var hull: Double
    var shields: [Double]
    var shieldHitTime: [Double] = [-100, -100, -100, -100]
    var shieldFlash: [Double] = [0, 0, 0, 0]
    var shieldRestoreTimer: Double = 0
    var reinforced: Facing? = nil
    var systems: [Subsystem]
    var weapons: [WeaponMount]
    var crew: Int
    var crewLossAccumulator: Double = 0
    var lastHullHit: Double = -100
    var lastCollision: Double = -100

    // Power
    var pips: [Int] = [4, 4, 4, 4]
    var overload = false
    var heat: Double = 0
    var overloadLockout = false
    var coreEjected = false
    var coreBreachTimer: Double? = nil

    // Fire control
    var targetID: ShipID? = nil
    var subsystemTarget: SubsystemTarget = .hull
    var autoFire = true

    // Sensors
    var scanTargetID: ShipID? = nil
    var scanProgress: Double = 0
    var scanned: Set<ShipID> = []
    var sweepCooldown: Double = 0
    var sweepTime: Double = -100

    // Shroud
    var shroud: ShroudState = .off
    var shroudTimer: Double = 0
    var lastFired: Double = -100
    var revealedUntil: Double = -100

    // Jump drive
    var jumpCharging = false
    var jumpCharge: Double = 0

    // Damage control
    var repairPriority: Int? = nil
    var repairing: [Int] = []

    // Status
    var alive = true
    var departed = false
    var surrendered = false
    var destroyedAt: Double? = nil
    var hailCooldown: Double = 0
    var smokeTimer: Double = 0

    var ai: AIState
    var stats = ShipStats()

    init(id: ShipID, cls: ShipClass, name: String, team: Team, position: Vec2, heading: Double, doctrine: Doctrine) {
        self.id = id
        self.cls = cls
        self.name = name
        self.team = team
        self.position = position
        self.heading = heading
        self.desiredHeading = heading
        self.hull = cls.maxHull
        self.shields = cls.shields
        self.crew = cls.crew

        var sys: [Subsystem] = [Subsystem(kind: .reactor, name: "Reactor Core")]
        if !cls.isStation {
            sys.append(Subsystem(kind: .engines, name: "Sublight Engines", location: .aft))
        }
        sys.append(Subsystem(kind: .shieldGenerator, name: "Shield Generator"))
        sys.append(Subsystem(kind: .sensors, name: "Sensor Array", location: .fore))
        if cls.hasJumpDrive {
            sys.append(Subsystem(kind: .jumpDrive, name: "Jump Drive", location: .aft))
        }
        if cls.hasShroud {
            sys.append(Subsystem(kind: .shroud, name: "Shroud Generator", location: .aft))
        }
        var mounts: [WeaponMount] = []
        for (i, m) in cls.mounts.enumerated() {
            sys.append(Subsystem(kind: .weapon, name: m.label, location: m.location, weaponIndex: i))
            let tubes = max(1, m.tubes ?? m.weapon.tubes)
            mounts.append(WeaponMount(spec: m.weapon,
                                      label: m.label,
                                      angle: deg(m.angle),
                                      arc: deg(m.arc),
                                      offset: m.offset * cls.length,
                                      systemIndex: sys.count - 1,
                                      reload: Array(repeating: 0, count: tubes),
                                      ammo: m.ammo ?? m.weapon.ammo))
        }
        self.systems = sys
        self.weapons = mounts
        self.ai = AIState(doctrine: doctrine)
    }

    // MARK: Status

    var radius: Double { cls.radius }
    var isActive: Bool { alive && !departed }
    var isCombatant: Bool { isActive && !surrendered && team != .neutral }
    var hullFraction: Double { max(0, hull) / cls.maxHull }
    var forward: Vec2 { Vec2.polar(heading) }

    func index(of kind: SystemKind) -> Int? {
        systems.firstIndex { $0.kind == kind }
    }

    /// Health 0…1 of a system; 1 if the ship doesn't have one.
    func health(_ kind: SystemKind) -> Double {
        guard let i = index(of: kind) else { return 1 }
        return systems[i].fraction
    }

    // MARK: Power

    var reactorEfficiency: Double {
        if coreEjected { return 0.25 }
        return 0.35 + 0.65 * health(.reactor)
    }

    var availablePips: Int {
        Int((16.0 * reactorEfficiency).rounded())
    }

    var allocatedPips: Int { pips.reduce(0, +) }

    private var overloadBoost: Double { overload ? 1.25 : 1.0 }

    func pipFactor(_ ch: PowerChannel) -> Double {
        Double(pips[ch.rawValue]) / 4.0 * overloadBoost
    }

    var weaponsFactor: Double { pipFactor(.weapons) }
    var shieldsFactor: Double { pipFactor(.shields) }
    var systemsFactor: Double { pipFactor(.systems) }
    var engineSpeedFactor: Double { (0.4 + 0.15 * Double(pips[0])) * (overload ? 1.1 : 1) }
    var engineTurnFactor: Double { (0.55 + 0.1125 * Double(pips[0])) * (overload ? 1.1 : 1) }

    /// Takes pips away (systems first) until the allocation fits the reactor.
    func enforcePowerBudget() {
        var guardCount = 0
        while allocatedPips > availablePips && guardCount < 64 {
            let order = [3, 0, 2, 1]
            var best = order[0]
            for i in order where pips[i] > pips[best] {
                best = i
            }
            if pips[best] == 0 { break }
            pips[best] -= 1
            guardCount += 1
        }
    }

    /// Sets one channel, borrowing from the fullest other channels if needed.
    func setPips(_ ch: PowerChannel, _ value: Int) {
        let c = ch.rawValue
        pips[c] = max(0, min(8, value))
        var guardCount = 0
        while allocatedPips > availablePips && guardCount < 64 {
            var best = -1
            for i in 0..<4 where i != c && pips[i] > 0 {
                if best < 0 || pips[i] > pips[best] { best = i }
            }
            if best < 0 {
                pips[c] = max(0, availablePips)
                break
            }
            pips[best] -= 1
            guardCount += 1
        }
    }

    func applyPreset(_ preset: PowerPreset) {
        let target = preset.pips
        let avail = availablePips
        if avail >= 16 {
            pips = target
            return
        }
        var scaled = target.map { Int(Double($0) * Double(avail) / 16.0) }
        var remaining = avail - scaled.reduce(0, +)
        let order = (0..<4).sorted { target[$0] > target[$1] }
        var k = 0
        while remaining > 0 && k < 32 {
            let i = order[k % 4]
            if scaled[i] < 8 {
                scaled[i] += 1
                remaining -= 1
            }
            k += 1
        }
        pips = scaled
    }

    // MARK: Movement

    var effectiveMaxSpeed: Double {
        if cls.isStation { return 0 }
        var s = cls.maxSpeed * engineSpeedFactor * (0.25 + 0.75 * health(.engines))
        if shroud == .on || shroud == .engaging { s *= 0.75 }
        if surrendered { s *= 0.3 }
        return s
    }

    /// Radians per second.
    var effectiveTurnRate: Double {
        if cls.isStation { return deg(cls.turnRate) }
        return deg(cls.turnRate) * engineTurnFactor * (0.35 + 0.65 * health(.engines))
    }

    var baseSensorRange: Double {
        cls.sensorRange * (0.3 + 0.7 * health(.sensors)) * (0.7 + 0.075 * Double(pips[3]))
    }

    // MARK: Shields

    var shieldsActive: Bool {
        alive && !surrendered && shroud == .off && shieldRestoreTimer <= 0 && health(.shieldGenerator) >= 0.15
    }

    func shieldCap(_ f: Facing) -> Double {
        cls.shields[f.rawValue] * (reinforced == f ? 1.25 : 1.0)
    }

    func shieldFraction(_ f: Facing) -> Double {
        clamp(shields[f.rawValue] / max(1, cls.shields[f.rawValue]), 0, 1.25)
    }

    /// Which of our shield facings points at a world position.
    func facing(toward point: Vec2) -> Facing {
        Facing.from(relativeAngle: (point - position).angle - heading)
    }

    // MARK: Weapons

    func mountWorldPosition(_ w: WeaponMount) -> Vec2 {
        position + w.offset.rotated(by: heading)
    }

    func weaponOperational(_ w: WeaponMount) -> Bool {
        systems[w.systemIndex].health >= 20
    }

    func inArc(_ w: WeaponMount, point: Vec2) -> Bool {
        let rel = wrapAngle((point - position).angle - heading - w.angle)
        return abs(rel) <= w.arc / 2
    }

    var bestBeamRange: Double {
        var r = 0.0
        for w in weapons where w.spec.isBeam && weaponOperational(w) {
            r = max(r, w.spec.range)
        }
        return r > 0 ? r : 600
    }

    var maxWeaponRange: Double {
        var r = 0.0
        for w in weapons where weaponOperational(w) && w.hasAmmo {
            r = max(r, w.spec.range)
        }
        return r > 0 ? r : 600
    }

    var torpedoAmmo: Int {
        weapons.filter { $0.spec.kind == .torpedo }.reduce(0) { $0 + ($1.ammo ?? 0) }
    }

    var displayClass: String { cls.displayName }
}
