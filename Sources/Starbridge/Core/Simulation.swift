// Simulation.swift — the battle simulation: a fixed-step world update that
// knows nothing about rendering. The macOS front end reads its state each
// frame and feeds player commands in through `perform(_:)` (Commands.swift).

import Foundation

final class Simulation {
    let info: ScenarioInfo
    let difficulty: Difficulty
    let seed: UInt64
    let dice: Dice          // gameplay randomness (deterministic per seed)
    let fx: Dice            // cosmetic randomness only

    private(set) var time: Double = 0
    var ships: [Ship] = []
    var projectiles: [Projectile] = []
    var effects: [Effect] = []
    var particles: [Particle] = []
    var asteroids: [Asteroid] = []
    var nebulae: [Nebula] = []
    var markers: [Marker] = []
    var ejectedCores: [EjectedCore] = []
    var log: [LogEntry] = []
    var sounds: [SoundEvent] = []
    var callouts: [String] = []
    var pendingHails: [PendingHail] = []
    var counters = BattleCounters()

    var outcome: Outcome? = nil
    var outcomeTime: Double = 0
    var objectiveLine = ""
    var boundary: Double = 5200
    var playerID: ShipID = -1
    var visualsEnabled = true
    var shake: Double = 0

    var script: ScenarioScript?
    var nextShipID = 1
    var nextProjectileID = 1
    var nextLogID = 1
    var boundaryWarned = false
    var nextAutoTargetTime: Double = 0
    var visibleToAllied: Set<ShipID> = []
    var visibleToHostile: Set<ShipID> = []

    init(info: ScenarioInfo, difficulty: Difficulty, seed: UInt64) {
        self.info = info
        self.difficulty = difficulty
        self.seed = seed
        self.dice = Dice(seed: seed)
        self.fx = Dice(seed: seed ^ 0xA5A5_5A5A_1234_8765)
        let s = info.makeScript()
        self.script = s
        s.setup(self)
        computeVisibility()
    }

    // MARK: - Lookup

    var player: Ship? { ship(playerID) }

    func ship(_ id: ShipID?) -> Ship? {
        guard let id = id else { return nil }
        for s in ships where s.id == id {
            return s
        }
        return nil
    }

    func isHostile(_ a: Ship, _ b: Ship) -> Bool {
        if a.team == .neutral || b.team == .neutral { return false }
        return a.team != b.team
    }

    func activeHostiles() -> [Ship] {
        ships.filter { $0.isCombatant && $0.team == .hostile }
    }

    func activeAllies() -> [Ship] {
        ships.filter { $0.isCombatant && $0.team == .allied }
    }

    /// True while any hostile is on our sensors.
    var enemiesInContact: Bool {
        ships.contains { $0.isCombatant && $0.team == .hostile && canSee(.allied, $0) }
    }

    // MARK: - Spawning

    @discardableResult
    func spawn(_ cls: ShipClass, name: String, team: Team, at pos: Vec2, heading: Double, doctrine: Doctrine) -> Ship {
        let s = Ship(id: nextShipID, cls: cls, name: name, team: team, position: pos, heading: heading, doctrine: doctrine)
        nextShipID += 1
        configureAI(s)
        if !cls.isStation {
            s.speed = cls.maxSpeed * 0.35
            s.velocity = Vec2.polar(heading, s.speed)
            s.throttle = 0.6
        } else {
            s.throttle = 0
        }
        ships.append(s)
        return s
    }

    @discardableResult
    func spawnPlayer(_ cls: ShipClass, name: String, at pos: Vec2, heading: Double) -> Ship {
        let s = spawn(cls, name: name, team: .allied, at: pos, heading: heading, doctrine: .line)
        s.isPlayer = true
        s.throttle = 0.4
        s.speed = cls.maxSpeed * 0.3
        s.velocity = Vec2.polar(heading, s.speed)
        playerID = s.id
        return s
    }

    func configureAI(_ s: Ship) {
        switch s.cls.faction {
        case .kharsk:
            s.ai.retreatAt = 0
            s.ai.ejectsCore = false
        case .veyl:
            s.ai.retreatAt = 0.3
        case .corsair:
            s.ai.retreatAt = 0.28
        case .compact:
            s.ai.retreatAt = 0.15
        case .civilian, .drone:
            s.ai.retreatAt = 0
            s.ai.ejectsCore = s.cls.faction == .civilian
        }
        s.ai.ejectAt = dice.range(3, 7)
        s.ai.flipTimer = dice.range(6, 14)
        s.ai.thinkTimer = dice.range(0, 0.4)
        s.orbitDirection = dice.sign()
    }

    /// Announces a ship dropping out of jump.
    func arrive(_ s: Ship, announce: Bool = true) {
        if visualsEnabled {
            effects.append(Effect(kind: .jumpFlash, position: s.position, duration: 1.1, size: s.cls.length, tint: tint(for: s)))
        }
        sound(.jumpIn, at: s.position)
        if announce {
            switch s.team {
            case .hostile:
                logMessage(.science, "Contact! \(s.cls.displayName) dropping out of jump at bearing \(pad3(bearingFromPlayer(s.position))).", .warning, speak: "New contact")
            case .allied:
                logMessage(.comms, "The \(s.name) has arrived.", .good)
            case .neutral:
                break
            }
        }
    }

    func bearingFromPlayer(_ p: Vec2) -> Int {
        guard let pl = player else { return 0 }
        return compassBearing((p - pl.position).angle)
    }

    func addAsteroidField(center: Vec2, radius: Double, count: Int, clearOf keepClear: [Vec2] = []) {
        var placed = 0
        var attempts = 0
        while placed < count && attempts < count * 20 {
            attempts += 1
            let a = dice.angle()
            let r = radius * dice.unit().squareRoot()
            let p = center + Vec2.polar(a, r)
            let size = dice.range(12, 42)
            if keepClear.contains(where: { $0.distance(to: p) < 220 + size }) { continue }
            if asteroids.contains(where: { $0.position.distance(to: p) < ($0.radius + size) * 1.1 }) { continue }
            var shape: [Double] = []
            let n = 7 + dice.int(4)
            for _ in 0..<n {
                shape.append(dice.range(0.72, 1.12))
            }
            asteroids.append(Asteroid(position: p, radius: size, rotation: dice.angle(),
                                      spin: dice.range(-0.4, 0.4), velocity: Vec2.polar(dice.angle(), dice.range(0, 5)),
                                      shape: shape))
            placed += 1
        }
    }

    func addNebula(center: Vec2, radius: Double, hue: Int) {
        var puffs: [NebulaPuff] = []
        for i in 0..<16 {
            let r = i == 0 ? 0 : radius * 0.78 * dice.unit().squareRoot()
            puffs.append(NebulaPuff(offset: Vec2.polar(dice.angle(), r),
                                    radius: radius * dice.range(0.3, 0.62),
                                    alpha: dice.range(0.10, 0.2)))
        }
        nebulae.append(Nebula(center: center, radius: radius, hue: hue, puffs: puffs))
    }

    // MARK: - Messages

    func logMessage(_ cat: LogCategory, _ text: String, _ sev: LogSeverity = .info, speak: String? = nil) {
        log.append(LogEntry(id: nextLogID, time: time, category: cat, text: text, severity: sev))
        nextLogID += 1
        if log.count > 400 { log.removeFirst(log.count - 400) }
        if let s = speak, visualsEnabled { callouts.append(s) }
    }

    func sound(_ cue: SoundCue, at p: Vec2? = nil, gain: Double = 1) {
        guard visualsEnabled else { return }
        sounds.append(SoundEvent(cue: cue, position: p, gain: gain))
    }

    func tint(for s: Ship) -> Int {
        switch s.cls.faction {
        case .compact, .civilian, .drone: return 0
        case .kharsk: return 1
        case .veyl: return 2
        case .corsair: return 3
        }
    }

    // MARK: - Main loop

    func step(_ dt: Double) {
        guard dt > 0 else { return }
        time += dt
        script?.update(self, dt: dt)

        for s in ships where s.isActive {
            updateSystems(s, dt)
        }
        for s in ships where s.isActive {
            if s.isPlayer && !s.autopilot {
                playerHelm(s, dt)
            } else {
                aiUpdate(s, dt)
            }
            updateMovement(s, dt)
            updateWeapons(s, dt)
        }
        updateProjectiles(dt)
        resolveCollisions()
        updateTerrain(dt)
        updateEjectedCores(dt)
        processHails(dt)
        updateEffects(dt)
        computeVisibility()
        autoTarget()
        checkOutcome()
        if !projectiles.isEmpty {
            projectiles.removeAll { !$0.alive }
        }
        if !visualsEnabled {
            sounds.removeAll()
            callouts.removeAll()
        }
    }

    /// Gives the player a target when they have none and a hostile is on sensors.
    func autoTarget() {
        guard let p = player, p.isActive, !p.autopilot, outcome == nil else { return }
        if let t = ship(p.targetID), t.isActive, canSee(.allied, t) { return }
        guard time >= nextAutoTargetTime else { return }
        nextAutoTargetTime = time + 0.5
        if let t = nearestHostile(to: p) {
            selectTarget(p, t.id)
        }
    }

    // MARK: - Ship systems

    func updateSystems(_ s: Ship, _ dt: Double) {
        s.enforcePowerBudget()
        updateHeat(s, dt)
        if !updateCoreBreach(s, dt) { return }
        updateShields(s, dt)
        updateShroud(s, dt)
        updateJump(s, dt)
        updateRepairs(s, dt)
        updateSensors(s, dt)
        s.hailCooldown = max(0, s.hailCooldown - dt)
        for i in 0..<4 {
            s.shieldFlash[i] = max(0, s.shieldFlash[i] - dt * 2.2)
        }
        if visualsEnabled { emitDamageSmoke(s, dt) }
    }

    func updateHeat(_ s: Ship, _ dt: Double) {
        if s.overload {
            let before = s.heat
            s.heat = min(1, s.heat + dt * 0.055)
            if s.heat >= 1 {
                s.overload = false
                s.overloadLockout = true
                damageSystem(s, kind: .reactor, amount: 12)
                if s.isPlayer {
                    logMessage(.engineering, "Reactor overheated — overload tripped. The core took damage.", .critical, speak: "Reactor overheat")
                    sound(.warning)
                }
            } else if s.isPlayer && before < 0.8 && s.heat >= 0.8 {
                logMessage(.engineering, "Reactor heat at 80 percent, Captain.", .warning)
            }
        } else {
            s.heat = max(0, s.heat - dt * 0.07)
            if s.overloadLockout && s.heat < 0.4 {
                s.overloadLockout = false
                if s.isPlayer { logMessage(.engineering, "Reactor temperature nominal. Overload available.", .good) }
            }
        }
    }

    /// Counts down a core breach. Returns false if the ship was destroyed.
    func updateCoreBreach(_ s: Ship, _ dt: Double) -> Bool {
        guard let t = s.coreBreachTimer else { return true }
        if s.coreEjected || s.health(.reactor) >= 0.15 {
            s.coreBreachTimer = nil
            if s.isPlayer {
                logMessage(.engineering, "Core stabilized. Breach averted.", .good, speak: "Core stabilized")
            } else if canSee(.allied, s) {
                logMessage(.tactical, "The \(s.name) has stabilized its reactor.", .warning)
            }
            return true
        }
        if !s.isPlayer || s.autopilot {
            if s.ai.ejectsCore && t < s.ai.ejectAt {
                ejectCore(s)
                return true
            }
        }
        let nt = t - dt
        s.coreBreachTimer = nt
        if s.isPlayer {
            for mark in [10.0, 5.0, 3.0] where t > mark && nt <= mark {
                logMessage(.engineering, "Core breach in \(Int(mark)) seconds!", .critical, speak: "Core breach in \(Int(mark)) seconds")
                sound(.coreBreach)
            }
        }
        if nt <= 0 {
            destroyShip(s, by: nil, cause: .coreBreach)
            return false
        }
        return true
    }

    func ejectCore(_ s: Ship) {
        guard !s.coreEjected, let ri = s.index(of: .reactor) else { return }
        s.coreEjected = true
        s.coreBreachTimer = nil
        s.overload = false
        s.systems[ri].health = 0
        s.enforcePowerBudget()
        let back = Vec2.polar(s.heading + .pi)
        ejectedCores.append(EjectedCore(position: s.position + back * (s.cls.length * 0.5),
                                        velocity: s.velocity * 0.4 + back * 45,
                                        timer: 4.0,
                                        blast: min(70, 25 + s.cls.maxHull * 0.06)))
        if s.isPlayer {
            logMessage(.engineering, "Core ejected! We're on emergency power.", .critical, speak: "Core ejected")
        } else if canSee(.allied, s) {
            logMessage(.tactical, "The \(s.name) has ejected its reactor core — they're running on batteries.", .good)
        }
    }

    func updateShields(_ s: Ship, _ dt: Double) {
        if s.shieldRestoreTimer > 0 {
            s.shieldRestoreTimer = max(0, s.shieldRestoreTimer - dt)
        }
        let gen = s.health(.shieldGenerator)
        let online = s.shieldsActive
        let nebula = inNebula(s.position)
        for f in Facing.allCases {
            let i = f.rawValue
            let cap = s.shieldCap(f)
            if !online {
                if gen < 0.15 || s.surrendered {
                    s.shields[i] = max(0, s.shields[i] - s.cls.shields[i] * 0.5 * dt)
                }
                continue
            }
            if s.shields[i] > cap {
                s.shields[i] = max(cap, s.shields[i] - s.cls.shields[i] * 0.15 * dt)
                continue
            }
            if time - s.shieldHitTime[i] < 2.0 { continue }
            var rate = s.cls.shieldRegen * s.cls.shields[i] * s.shieldsFactor * (0.25 + 0.75 * gen)
            if let r = s.reinforced {
                rate *= (r == f) ? 1.8 : 0.6
            }
            if nebula { rate *= 0.35 }
            s.shields[i] = min(cap, s.shields[i] + rate * dt)
        }
    }

    func updateShroud(_ s: Ship, _ dt: Double) {
        guard s.cls.hasShroud else { return }
        switch s.shroud {
        case .engaging:
            s.shroudTimer -= dt
            if s.shroudTimer <= 0 { s.shroud = .on }
        case .disengaging:
            s.shroudTimer -= dt
            if s.shroudTimer <= 0 {
                s.shroud = .off
                s.shieldRestoreTimer = 1.5
            }
        case .on:
            if s.health(.shroud) < 0.25 || s.pips[PowerChannel.systems.rawValue] < 1 {
                s.shroud = .off
                s.shieldRestoreTimer = 2.5
                s.revealedUntil = time + 4
                if visualsEnabled {
                    effects.append(Effect(kind: .shroudRipple, position: s.position, shipID: s.id, duration: 1.2, size: s.cls.length, tint: 2))
                }
                if s.team == .hostile {
                    logMessage(.science, "The \(s.name)'s shroud has collapsed! She's exposed.", .good, speak: "Enemy shroud collapsed")
                }
            }
        case .off:
            break
        }
    }

    @discardableResult
    func engageShroud(_ s: Ship) -> Bool {
        guard s.cls.hasShroud, s.shroud == .off, s.health(.shroud) >= 0.5, time - s.lastFired > 3.5,
              s.pips[PowerChannel.systems.rawValue] >= 1 else { return false }
        s.shroud = .engaging
        s.shroudTimer = 2.0
        s.weapons.indices.forEach { s.weapons[$0].burstLeft = 0 }
        if visualsEnabled {
            effects.append(Effect(kind: .shroudRipple, position: s.position, shipID: s.id, duration: 2.0, size: s.cls.length, tint: 2))
        }
        if canSee(.allied, s) || s.team == .allied {
            sound(.shroudOn, at: s.position)
            if s.team == .hostile {
                logMessage(.science, "The \(s.name) is engaging her shroud — she's fading from sensors.", .warning)
            }
        }
        return true
    }

    func disengageShroud(_ s: Ship) {
        guard s.shroud == .on || s.shroud == .engaging else { return }
        s.shroud = .disengaging
        s.shroudTimer = 1.5
        if visualsEnabled {
            effects.append(Effect(kind: .shroudRipple, position: s.position, shipID: s.id, duration: 1.5, size: s.cls.length, tint: 2))
        }
        sound(.shroudOff, at: s.position)
        if s.team == .hostile {
            logMessage(.science, "Contact! A \(s.cls.displayName) is dropping its shroud at bearing \(pad3(bearingFromPlayer(s.position)))!", .critical, speak: "Shrouded ship, attacking")
        }
    }

    func updateJump(_ s: Ship, _ dt: Double) {
        guard s.jumpCharging else { return }
        let h = s.health(.jumpDrive)
        var reason: String? = nil
        if h < 0.5 { reason = "the jump drive is damaged" }
        if inNebula(s.position) { reason = "nebula interference" }
        if s.coreBreachTimer != nil { reason = "the reactor is unstable" }
        if let r = reason {
            s.jumpCharging = false
            s.jumpCharge = 0
            if s.isPlayer { logMessage(.helm, "Jump charge aborted — \(r).", .warning) }
            if s.ai.mode == .retreat { s.ai.mode = .engage }
            return
        }
        let before = s.jumpCharge
        s.jumpCharge = min(1, s.jumpCharge + dt / 10.0 * h * (0.7 + 0.075 * Double(s.pips[0])))
        if before < 1 && s.jumpCharge >= 1 {
            if s.isPlayer && !s.autopilot {
                logMessage(.helm, "Jump drive charged. Ready to jump on your order.", .good, speak: "Jump drive ready")
            } else {
                performJump(s)
            }
        }
    }

    func performJump(_ s: Ship) {
        guard s.isActive else { return }
        s.departed = true
        s.jumpCharging = false
        if visualsEnabled {
            effects.append(Effect(kind: .jumpFlash, position: s.position, duration: 1.1, size: s.cls.length, tint: tint(for: s)))
        }
        if canSee(.allied, s) || s.team == .allied { sound(.jumpOut, at: s.position) }
        for o in ships where o.targetID == s.id {
            o.targetID = nil
            if o.helmMode != .manual { o.helmMode = .manual }
        }
        if s.isPlayer { return }
        switch s.team {
        case .hostile:
            counters.enemiesFled += 1
            logMessage(.tactical, "The \(s.name) has jumped away.", .info)
        case .allied:
            logMessage(.comms, "The \(s.name) has jumped clear.", .info)
        case .neutral:
            break
        }
        script?.shipDeparted(self, s)
    }

    func updateRepairs(_ s: Ship, _ dt: Double) {
        let teams = s.cls.repairTeams
        guard teams > 0, s.crew > 0, !s.surrendered else {
            s.repairing = []
            return
        }
        var candidates = s.systems.indices.filter { i in
            s.systems[i].health < 100 && !(s.systems[i].kind == .reactor && s.coreEjected)
        }
        if candidates.isEmpty {
            s.repairing = []
            return
        }
        candidates.sort { repairScore(s, $0) > repairScore(s, $1) }
        let assigned = Array(candidates.prefix(teams))
        s.repairing = assigned
        let crewFactor = 0.4 + 0.6 * Double(s.crew) / Double(max(1, s.cls.crew))
        let rate = 2.6 * crewFactor * (0.5 + 0.125 * Double(s.pips[PowerChannel.systems.rawValue]))
        for i in assigned {
            var r = rate
            if s.systems[i].health < 20 { r *= 0.6 }
            let wasOffline = s.systems[i].isOffline
            s.systems[i].health = min(100, s.systems[i].health + r * dt)
            if wasOffline && !s.systems[i].isOffline && s.isPlayer {
                logMessage(.damage, "\(s.systems[i].name) back online.", .good)
            }
        }
    }

    func repairScore(_ s: Ship, _ i: Int) -> Double {
        let sys = s.systems[i]
        var score = 100 - sys.health
        if s.coreBreachTimer != nil && sys.kind == .reactor { score += 1000 }
        if s.repairPriority == i { score += 500 }
        if sys.isOffline { score += 60 }
        switch sys.kind {
        case .reactor: score += 25
        case .shieldGenerator: score += 20
        case .engines: score += 12
        default: break
        }
        return score
    }

    func updateSensors(_ s: Ship, _ dt: Double) {
        s.sweepCooldown = max(0, s.sweepCooldown - dt)
        guard let tid = s.scanTargetID else { return }
        guard let t = ship(tid), t.isActive, canSee(s.team, t) else {
            if s.isPlayer && s.scanProgress > 0 {
                logMessage(.science, "Scan interrupted — we've lost the contact.", .warning)
            }
            s.scanTargetID = nil
            s.scanProgress = 0
            return
        }
        if t.position.distance(to: s.position) > sensorRange(of: s) { return }
        let rate = (1.0 / 3.5) * max(0.25, s.systemsFactor) * (0.2 + 0.8 * s.health(.sensors))
        s.scanProgress += rate * dt
        if s.scanProgress >= 1 {
            s.scanned.insert(tid)
            s.scanTargetID = nil
            s.scanProgress = 0
            if s.isPlayer {
                reportScan(t)
                sound(.scan)
            }
        }
    }

    func reportScan(_ t: Ship) {
        var weakest = Facing.fore
        var weakestValue = Double.infinity
        for f in Facing.allCases where t.shields[f.rawValue] < weakestValue {
            weakestValue = t.shields[f.rawValue]
            weakest = f
        }
        logMessage(.science, "Scan complete: \(t.cls.displayName) \(t.name), crew \(t.crew). Hull at \(Int(t.hullFraction * 100)) percent.", .info)
        var notes: [String] = []
        notes.append("Weakest shield: \(weakest.name.lowercased()) (\(Int(weakestValue))).")
        let damaged = t.systems.filter { $0.health < 60 }.sorted { $0.health < $1.health }.prefix(2)
        for d in damaged {
            notes.append("\(d.name) at \(Int(d.health))%.")
        }
        switch t.cls.faction {
        case .kharsk: notes.append("Kharsk designs armour the prow; their stern shields are thin.")
        case .veyl: notes.append("Her shroud needs main power — hitting her sensors or reactor will strip it away.")
        case .corsair: notes.append("Patchwork systems. Damage her enough and she may give up.")
        default: break
        }
        logMessage(.science, notes.joined(separator: " "), .info)
        logMessage(.tactical, "Subsystem targeting is available on the \(t.name).", .good)
    }

    @discardableResult
    func sensorSweep(_ s: Ship) -> Bool {
        guard s.sweepCooldown <= 0, s.health(.sensors) > 0.2 else { return false }
        s.sweepCooldown = 15
        s.sweepTime = time
        let r = sensorRange(of: s) * 1.25
        var found = 0
        for t in ships where t.isActive && t.team != s.team && t.position.distance(to: s.position) <= r {
            let hidden = t.shroud == .on || t.shroud == .engaging || inNebula(t.position)
            t.revealedUntil = time + 6
            if hidden { found += 1 }
        }
        if visualsEnabled {
            effects.append(Effect(kind: .sweepRing, position: s.position, shipID: s.id, duration: 1.4, size: r))
        }
        if s.isPlayer {
            sound(.sweep)
            if found > 0 {
                logMessage(.science, "Sensor sweep resolved \(found) hidden contact\(found == 1 ? "" : "s")! They're marked for six seconds.", .good, speak: "Hidden contact resolved")
            } else {
                logMessage(.science, "Sensor sweep complete. No hidden contacts in range.", .info)
            }
        }
        computeVisibility()
        return true
    }

    func emitDamageSmoke(_ s: Ship, _ dt: Double) {
        let f = s.hullFraction
        guard f < 0.6 else { return }
        s.smokeTimer -= dt
        if s.smokeTimer > 0 { return }
        s.smokeTimer = 0.05 + f * 0.3
        let local = Vec2(fx.range(-0.3, 0.3) * s.cls.length, fx.range(-0.15, 0.15) * s.cls.length)
        let p = s.position + local.rotated(by: s.heading)
        particles.append(Particle(kind: .smoke, position: p,
                                  velocity: s.velocity * 0.3 + Vec2.polar(fx.angle(), fx.range(5, 18)),
                                  life: fx.range(1.2, 2.4), size: fx.range(4, 9) * s.cls.length / 40))
        if f < 0.3 && fx.chance(0.5) {
            particles.append(Particle(kind: .fire, position: p,
                                      velocity: s.velocity * 0.5 + Vec2.polar(fx.angle(), fx.range(10, 30)),
                                      life: fx.range(0.3, 0.6), size: fx.range(2, 4)))
        }
    }

    // MARK: - Visibility

    func inNebula(_ p: Vec2) -> Bool {
        for n in nebulae where p.distance(to: n.center) < n.radius {
            return true
        }
        return false
    }

    func sensorRange(of s: Ship) -> Double {
        s.baseSensorRange * (inNebula(s.position) ? 0.5 : 1)
    }

    func canSee(_ team: Team, _ target: Ship) -> Bool {
        if !target.isActive { return false }
        if target.team == team { return true }
        switch team {
        case .allied: return visibleToAllied.contains(target.id)
        case .hostile: return visibleToHostile.contains(target.id)
        case .neutral: return true
        }
    }

    func computeVisibility() {
        visibleToAllied = visibilitySet(for: .allied)
        visibleToHostile = visibilitySet(for: .hostile)
    }

    func visibilitySet(for team: Team) -> Set<ShipID> {
        var result = Set<ShipID>()
        let observers = ships.filter { $0.isActive && $0.team == team && !$0.surrendered }
        let ranges = observers.map { sensorRange(of: $0) }
        for t in ships where t.isActive && t.team != team {
            let shrouded = t.shroud == .on
            let hiddenInNebula = inNebula(t.position)
            let revealed = t.revealedUntil > time
            for (i, o) in observers.enumerated() {
                let d = o.position.distance(to: t.position)
                if d > ranges[i] * (revealed ? 1.25 : 1.0) { continue }
                if revealed {
                    result.insert(t.id)
                    break
                }
                if shrouded {
                    if d < 220 {
                        result.insert(t.id)
                        break
                    }
                    continue
                }
                if hiddenInNebula && d > 520 { continue }
                result.insert(t.id)
                break
            }
        }
        return result
    }

    // MARK: - Movement

    func playerHelm(_ s: Ship, _ dt: Double) {
        switch s.helmMode {
        case .manual:
            if s.turnInput != 0 {
                s.desiredHeading = wrapAngle(s.heading + s.turnInput * 0.6)
                s.courseMarker = nil
            }
        case .pursue:
            if let t = ship(s.targetID), t.isActive, canSee(s.team, t) {
                steerPursue(s, t)
                let dist = s.position.distance(to: t.position)
                let standoff = s.bestBeamRange * 0.5
                if dist > standoff {
                    s.throttle = 1
                } else {
                    s.throttle = clamp(t.speed / max(1, s.effectiveMaxSpeed), 0.2, 1)
                }
            } else {
                s.helmMode = .manual
                logMessage(.helm, "Pursuit target lost. Holding course.", .info)
            }
        case .orbit:
            if let t = ship(s.targetID), t.isActive, canSee(s.team, t) {
                steerOrbit(s, t, range: s.bestBeamRange * 0.62)
            } else {
                s.helmMode = .manual
                logMessage(.helm, "Orbit target lost. Holding course.", .info)
            }
        }
    }

    func updateMovement(_ s: Ship, _ dt: Double) {
        if s.cls.isStation {
            s.heading = wrapAngle(s.heading + s.effectiveTurnRate * dt)
            s.velocity = .zero
            s.speed = 0
            return
        }
        var target = s.desiredHeading
        if s.evasive {
            s.evasivePhase += dt
            target += sin(s.evasivePhase * 1.7) * 0.5
        }
        let maxTurn = s.effectiveTurnRate * dt
        let turn = clamp(wrapAngle(target - s.heading), -maxTurn, maxTurn)
        s.heading = wrapAngle(s.heading + turn)
        s.turnRateNow = turn / dt

        let targetSpeed = clamp(s.throttle, 0, 1) * s.effectiveMaxSpeed * (s.evasive ? 0.92 : 1)
        let slowing = targetSpeed < s.speed
        let accel = s.cls.acceleration * (0.4 + 0.6 * s.health(.engines)) * (slowing ? 1.6 : 1.0)
        s.speed = approach(s.speed, targetSpeed, accel * dt)
        let desiredVel = Vec2.polar(s.heading, s.speed)
        let grip = min(1, dt * 2.2)
        s.velocity = s.velocity + (desiredVel - s.velocity) * grip
        s.position += s.velocity * dt

        let d = s.position.length
        if d > boundary {
            s.velocity -= s.position.normalized * ((d - boundary) * 0.8 * dt)
            if s.isPlayer && !boundaryWarned {
                boundaryWarned = true
                logMessage(.helm, "We're leaving the operational area, Captain. Recommend we come about.", .warning)
            }
        } else if s.isPlayer && d < boundary * 0.9 {
            boundaryWarned = false
        }
    }

    func steerPursue(_ s: Ship, _ t: Ship) {
        let lead = interceptPoint(shooter: s.position, target: t.position, targetVelocity: t.velocity,
                                  projectileSpeed: max(60, s.effectiveMaxSpeed))
        s.desiredHeading = (lead - s.position).angle
    }

    /// Circles the target at range R; orbitDirection +1 keeps it on our starboard side.
    func steerOrbit(_ s: Ship, _ t: Ship, range R: Double) {
        let toT = t.position - s.position
        let dist = toT.length
        let bearing = toT.angle
        let err = clamp((dist - R) / max(1, R), -1, 1)
        let tangent = bearing - s.orbitDirection * .pi / 2
        s.desiredHeading = wrapAngle(tangent + s.orbitDirection * err * deg(60))
        if s.isPlayer && !s.autopilot {
            s.throttle = max(s.throttle, 0.6)
        }
    }

    func steerToward(_ s: Ship, _ p: Vec2, arriveRadius: Double) {
        let d = p - s.position
        s.desiredHeading = d.angle
        let dist = d.length
        s.throttle = dist < arriveRadius ? 0.2 : (dist < arriveRadius * 3 ? 0.6 : 1.0)
    }

    // MARK: - World

    func updateTerrain(_ dt: Double) {
        for i in asteroids.indices {
            asteroids[i].rotation += asteroids[i].spin * dt
            asteroids[i].position += asteroids[i].velocity * dt
        }
    }

    func updateEjectedCores(_ dt: Double) {
        guard !ejectedCores.isEmpty else { return }
        var remaining: [EjectedCore] = []
        for var c in ejectedCores {
            c.position += c.velocity * dt
            c.velocity *= (1 - min(1, dt * 0.3))
            c.timer -= dt
            if c.timer <= 0 {
                explosion(at: c.position, size: 46, velocity: .zero, tint: 4)
                let radius = 240.0
                for o in ships where o.isActive {
                    let d = o.position.distance(to: c.position)
                    if d < radius {
                        applyHit(target: o, attacker: nil, damage: c.blast * (1 - d / radius),
                                 shieldFactor: 1, hullFactor: 1, from: c.position, subsystem: .hull)
                    }
                }
            } else {
                remaining.append(c)
            }
        }
        ejectedCores = remaining
    }

    func updateEffects(_ dt: Double) {
        if !effects.isEmpty {
            for i in effects.indices {
                effects[i].age += dt
            }
            effects.removeAll { $0.age >= $0.duration }
        }
        if !particles.isEmpty {
            let drag = 1 - min(1, dt * 0.8)
            for i in particles.indices {
                particles[i].age += dt
                particles[i].position += particles[i].velocity * dt
                particles[i].velocity *= drag
                particles[i].rotation += particles[i].spin * dt
            }
            particles.removeAll { $0.age >= $0.life }
            if particles.count > 2200 {
                particles.removeFirst(particles.count - 2200)
            }
        }
        shake = max(0, shake - dt * 2.5)
    }

    // MARK: - Outcome

    func checkOutcome() {
        guard outcome == nil else { return }
        if let p = player {
            if !p.alive {
                setOutcome(Outcome(kind: .defeat, title: "SHIP LOST",
                                   detail: "The \(p.name) was destroyed. Her escape pods were recovered by the fleet two days later."))
                return
            }
            if p.departed {
                setOutcome(script?.playerJumped(self) ?? Outcome(kind: .withdrawal, title: "WITHDRAWAL", detail: "You jumped clear of the battle."))
                return
            }
        }
        if let o = script?.evaluate(self) {
            setOutcome(o)
        }
    }

    func setOutcome(_ o: Outcome) {
        guard outcome == nil else { return }
        outcome = o
        outcomeTime = time
        switch o.kind {
        case .victory:
            logMessage(.command, o.title + " — " + o.detail, .good)
            sound(.victory)
        case .defeat:
            logMessage(.command, o.title + " — " + o.detail, .critical)
            sound(.defeat)
        case .withdrawal:
            logMessage(.command, o.title + " — " + o.detail, .warning)
        }
    }
}
