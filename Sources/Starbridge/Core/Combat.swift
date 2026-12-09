// Combat.swift — weapons fire, projectiles, damage resolution, collisions
// and ship destruction.

import Foundation

extension Simulation {

    // MARK: - Reloading and bursts

    func updateWeapons(_ s: Ship, _ dt: Double) {
        let wf = s.weaponsFactor
        for wi in s.weapons.indices {
            let sysH = s.systems[s.weapons[wi].systemIndex].fraction
            if sysH >= 0.2 {
                let rate = wf * (0.5 + 0.5 * sysH)
                for ti in s.weapons[wi].reload.indices where s.weapons[wi].reload[ti] > 0 {
                    s.weapons[wi].reload[ti] = max(0, s.weapons[wi].reload[ti] - dt * rate)
                }
            }
            if s.weapons[wi].burstLeft > 0 {
                s.weapons[wi].burstTimer -= dt
                if s.weapons[wi].burstTimer <= 0 {
                    fireBurstShot(s, wi)
                }
            }
        }
        if s.isPlayer && !s.autopilot && s.autoFire && s.shroud == .off,
           let t = ship(s.targetID), t.isCombatant, isHostile(s, t), canSee(s.team, t) {
            fireBeams(s, at: t)
        }
    }

    // MARK: - Fire control

    func canFire(_ s: Ship, _ wi: Int, at t: Ship) -> Bool {
        let w = s.weapons[wi]
        guard w.isReady, s.weaponOperational(w) else { return false }
        let d = s.position.distance(to: t.position) - t.radius * 0.5
        guard d <= w.spec.range else { return false }
        guard s.inArc(w, point: t.position) else { return false }
        if w.spec.isBeam && !lineOfSight(s.mountWorldPosition(w), t.position) { return false }
        return true
    }

    func lineOfSight(_ a: Vec2, _ b: Vec2) -> Bool {
        for r in asteroids where segmentIntersectsCircle(a, b, center: r.position, radius: r.radius * 0.85) {
            return false
        }
        return true
    }

    /// Fires every beam that bears on the target. Returns how many fired.
    @discardableResult
    func fireBeams(_ s: Ship, at t: Ship) -> Int {
        guard s.shroud == .off, !s.surrendered else { return 0 }
        var fired = 0
        for wi in s.weapons.indices where s.weapons[wi].spec.isBeam {
            if canFire(s, wi, at: t) {
                fireWeapon(s, wi, at: t)
                fired += 1
            }
        }
        return fired
    }

    /// Fires one torpedo, or every loaded tube that bears when `spread` is set.
    @discardableResult
    func fireTorpedoes(_ s: Ship, at t: Ship, spread: Bool) -> Int {
        guard s.shroud == .off, !s.surrendered else { return 0 }
        var fired = 0
        for wi in s.weapons.indices where s.weapons[wi].spec.kind == .torpedo {
            guard canFire(s, wi, at: t) else { continue }
            if spread {
                let n = min(s.weapons[wi].readyTubes, s.weapons[wi].ammo ?? 99)
                for k in 0..<n {
                    let offset = n > 1 ? (Double(k) - Double(n - 1) / 2) * 0.2 : 0
                    if consumeTube(s, wi) {
                        launchTorpedo(s, wi, t, angleOffset: offset)
                        fired += 1
                    }
                }
            } else if consumeTube(s, wi) {
                launchTorpedo(s, wi, t, angleOffset: 0)
                return 1
            }
        }
        return fired
    }

    /// Marks one loaded tube as fired and spends ammunition.
    func consumeTube(_ s: Ship, _ wi: Int) -> Bool {
        guard s.weapons[wi].hasAmmo,
              let tube = s.weapons[wi].reload.firstIndex(where: { $0 <= 0 }) else { return false }
        s.weapons[wi].reload[tube] = s.weapons[wi].spec.cooldown
        if let a = s.weapons[wi].ammo {
            s.weapons[wi].ammo = a - 1
        }
        s.lastFired = time
        return true
    }

    func fireWeapon(_ s: Ship, _ wi: Int, at t: Ship) {
        guard consumeTube(s, wi) else { return }
        let spec = s.weapons[wi].spec
        switch spec.kind {
        case .beam, .lance:
            resolveBeam(s, wi, t)
        case .pulse, .missile:
            s.weapons[wi].burstLeft = spec.burst
            s.weapons[wi].burstTimer = 0
            s.weapons[wi].burstTargetID = t.id
            s.weapons[wi].burstSubsystem = s.subsystemTarget
            if spec.kind == .missile { sound(.missile, at: s.position) }
            fireBurstShot(s, wi)
        case .torpedo:
            launchTorpedo(s, wi, t, angleOffset: 0)
        }
    }

    // MARK: - Beams

    func resolveBeam(_ s: Ship, _ wi: Int, _ t: Ship) {
        let w = s.weapons[wi]
        let spec = w.spec
        let from = s.mountWorldPosition(w)
        let dist = from.distance(to: t.position)
        let over = clamp((dist - spec.optimalRange) / max(1, spec.range - spec.optimalRange), 0, 1)

        var p = spec.accuracy
        p *= 1 - 0.25 * over
        p *= 1 - 0.12 * clamp(t.speed / 180, 0, 1)
        if t.evasive { p *= 0.72 }
        if s.evasive { p *= 0.85 }
        p *= 0.7 + 0.3 * s.health(.sensors)
        p += 0.015 * Double(s.pips[PowerChannel.systems.rawValue] - 4)
        if s.team == .hostile { p *= difficulty.enemyAccuracy }
        if t.cls.isStation { p = max(p, 0.97) }
        p = clamp(p, 0.05, 0.99)
        let hit = dice.chance(p)
        s.stats.shotsFired += 1

        let damage = spec.damage * (1 - 0.4 * over)
        var fxEffect = Effect(kind: .beam, position: from, shipID: s.id, startOffset: w.offset,
                              visual: spec.visual, duration: spec.beamDuration, size: 1, hit: hit, seed: fx.unit())
        if hit {
            let facing = t.facing(toward: from)
            let shielded = t.shieldsActive && t.shields[facing.rawValue] > 1
            let dirLocal = (from - t.position).normalized.rotated(by: -t.heading)
            let r = shielded ? t.cls.length * 0.62 : t.radius * 0.55
            fxEffect.targetID = t.id
            fxEffect.endOffset = dirLocal * r + Vec2(fx.range(-3, 3), fx.range(-3, 3))
            fxEffect.end = t.position + fxEffect.endOffset.rotated(by: t.heading)
        } else {
            let side = Vec2.polar((t.position - from).angle + .pi / 2) * (t.radius * fx.range(1.6, 2.6) * fx.sign())
            let past = (t.position - from).normalized * fx.range(40, 120)
            fxEffect.end = t.position + side + past
        }
        if visualsEnabled { effects.append(fxEffect) }
        sound(beamCue(spec.visual), at: from, gain: 0.8)
        if hit {
            applyHit(target: t, attacker: s, damage: damage, shieldFactor: spec.shieldFactor,
                     hullFactor: spec.hullFactor, from: from, subsystem: s.subsystemTarget)
        }
    }

    func beamCue(_ v: WeaponVisual) -> SoundCue {
        switch v {
        case .heavyBeam, .stationBeam: return .heavyBeam
        case .ionLance: return .lance
        case .needleBeam: return .needle
        case .corsairBeam: return .corsairBeam
        case .droneZap: return .droneZap
        default: return .beam
        }
    }

    // MARK: - Projectiles

    func launchTorpedo(_ s: Ship, _ wi: Int, _ t: Ship, angleOffset: Double) {
        let w = s.weapons[wi]
        let spec = w.spec
        let from = s.mountWorldPosition(w)
        let aim = interceptPoint(shooter: from, target: t.position, targetVelocity: t.velocity,
                                 projectileSpeed: spec.projectileSpeed)
        let dir = (aim - from).angle + angleOffset
        let p = Projectile(id: nextProjectileID, visual: spec.visual, kind: spec.kind, ownerID: s.id, team: s.team,
                           position: from, velocity: Vec2.polar(dir, spec.projectileSpeed),
                           targetID: t.id, damage: spec.damage, shieldFactor: spec.shieldFactor,
                           hullFactor: spec.hullFactor, turnRate: spec.turnRate, speed: spec.projectileSpeed,
                           life: spec.projectileLife * 1.15, subsystem: s.subsystemTarget)
        nextProjectileID += 1
        projectiles.append(p)
        s.stats.shotsFired += 1
        if s.isPlayer { s.stats.torpedoesFired += 1 }
        sound(spec.visual == .siegeTorpedo ? .siege : .torpedo, at: from)
        if s.team == .hostile && t.isPlayer && spec.visual == .siegeTorpedo {
            logMessage(.tactical, "Siege torpedo inbound from the \(s.name)!", .warning, speak: "Torpedo inbound")
        }
    }

    func fireBurstShot(_ s: Ship, _ wi: Int) {
        let spec = s.weapons[wi].spec
        s.weapons[wi].burstLeft -= 1
        s.weapons[wi].burstTimer = spec.burstInterval
        guard s.isActive, s.shroud == .off, !s.surrendered,
              let t = ship(s.weapons[wi].burstTargetID), t.isActive else {
            s.weapons[wi].burstLeft = 0
            return
        }
        let w = s.weapons[wi]
        let from = s.mountWorldPosition(w)
        let shotIndex = spec.burst - s.weapons[wi].burstLeft - 1
        if spec.kind == .pulse {
            let aim = interceptPoint(shooter: from, target: t.position, targetVelocity: t.velocity,
                                     projectileSpeed: spec.projectileSpeed)
            var acc = spec.accuracy * (0.7 + 0.3 * s.health(.sensors))
            if s.team == .hostile { acc *= difficulty.enemyAccuracy }
            if t.evasive { acc *= 0.8 }
            if s.evasive { acc *= 0.9 }
            let jitter = (1 - clamp(acc, 0, 1)) * 0.35 * dice.range(-1, 1)
            let dir = (aim - from).angle + jitter
            projectiles.append(Projectile(id: nextProjectileID, visual: spec.visual, kind: .pulse, ownerID: s.id,
                                          team: s.team, position: from, velocity: Vec2.polar(dir, spec.projectileSpeed),
                                          targetID: nil, damage: spec.damage, shieldFactor: spec.shieldFactor,
                                          hullFactor: spec.hullFactor, turnRate: 0, speed: spec.projectileSpeed,
                                          life: spec.projectileLife * 1.05, subsystem: w.burstSubsystem))
            sound(.pulse, at: from, gain: 0.55)
        } else {
            let fan = (Double(shotIndex) - Double(spec.burst - 1) / 2) * 0.32
            let dir = (t.position - from).angle + fan + dice.range(-0.08, 0.08)
            projectiles.append(Projectile(id: nextProjectileID, visual: spec.visual, kind: .missile, ownerID: s.id,
                                          team: s.team, position: from, velocity: Vec2.polar(dir, spec.projectileSpeed * 0.7),
                                          targetID: t.id, damage: spec.damage, shieldFactor: spec.shieldFactor,
                                          hullFactor: spec.hullFactor, turnRate: spec.turnRate, speed: spec.projectileSpeed,
                                          life: spec.projectileLife * 1.2, subsystem: w.burstSubsystem))
        }
        nextProjectileID += 1
        s.stats.shotsFired += 1
        s.lastFired = time
    }

    func updateProjectiles(_ dt: Double) {
        guard !projectiles.isEmpty else { return }
        for i in projectiles.indices where projectiles[i].alive {
            var p = projectiles[i]
            p.age += dt
            p.life -= dt
            if p.life <= 0 {
                p.alive = false
                if p.kind == .torpedo && visualsEnabled {
                    effects.append(Effect(kind: .torpedoBurst, position: p.position, visual: p.visual, duration: 0.5, size: 0.6))
                }
                projectiles[i] = p
                continue
            }
            if p.turnRate > 0, let t = ship(p.targetID), t.isActive, canSee(p.team, t) || p.age < 0.6 {
                let aim = interceptPoint(shooter: p.position, target: t.position, targetVelocity: t.velocity,
                                         projectileSpeed: p.speed)
                let desired = (aim - p.position).angle
                let cur = p.velocity.angle
                let turn = clamp(wrapAngle(desired - cur), -p.turnRate * dt, p.turnRate * dt)
                let spd = min(p.speed, p.velocity.length + p.speed * 1.5 * dt)
                p.velocity = Vec2.polar(cur + turn, spd)
            } else if p.kind != .pulse {
                let spd = min(p.speed, p.velocity.length + p.speed * 1.5 * dt)
                p.velocity = Vec2.polar(p.velocity.angle, spd)
            }
            let old = p.position
            p.position += p.velocity * dt

            var struck: Ship? = nil
            for s in ships where s.isActive && s.team != p.team && s.id != p.ownerID {
                if s.team == .neutral && s.id != p.targetID { continue }
                let r = s.shieldsActive ? s.cls.length * 0.55 : s.radius
                if segmentIntersectsCircle(old, p.position, center: s.position, radius: r + (p.kind == .pulse ? 2 : 6)) {
                    struck = s
                    break
                }
            }
            if let s = struck {
                p.alive = false
                let attacker = ship(p.ownerID)
                let source = old - p.velocity.normalized * 30
                if visualsEnabled {
                    let big = p.kind == .torpedo
                    effects.append(Effect(kind: big ? .torpedoBurst : .flash, position: p.position, visual: p.visual,
                                          duration: big ? 0.7 : 0.25, size: big ? 1.0 : 0.4))
                }
                applyHit(target: s, attacker: attacker, damage: p.damage, shieldFactor: p.shieldFactor,
                         hullFactor: p.hullFactor, from: source, subsystem: p.subsystem)
            } else {
                for a in asteroids where segmentIntersectsCircle(old, p.position, center: a.position, radius: a.radius) {
                    p.alive = false
                    if visualsEnabled {
                        effects.append(Effect(kind: p.kind == .torpedo ? .torpedoBurst : .flash, position: p.position,
                                              visual: p.visual, duration: 0.4, size: p.kind == .torpedo ? 0.8 : 0.3))
                        if p.kind == .torpedo { sound(.explosionSmall, at: p.position, gain: 0.5) }
                    }
                    break
                }
            }
            projectiles[i] = p
        }
    }

    // MARK: - Damage

    func applyHit(target t: Ship, attacker: Ship?, damage rawDamage: Double, shieldFactor: Double,
                  hullFactor: Double, from source: Vec2, subsystem: SubsystemTarget) {
        guard t.isActive else { return }
        var damage = rawDamage
        if let a = attacker {
            if a.team == .hostile { damage *= difficulty.enemyDamage }
            a.stats.hits += 1
        }
        let facing = t.facing(toward: source)
        let fi = facing.rawValue
        var hullDamage = 0.0
        var absorbed = 0.0

        if t.shieldsActive && t.shields[fi] > 0 {
            let sd = damage * shieldFactor
            let cur = t.shields[fi]
            let weak = cur < t.cls.shields[fi] * 0.2
            let absorbable = sd * (weak ? 0.75 : 1.0)
            absorbed = min(cur, absorbable)
            t.shields[fi] = cur - absorbed
            let remainingFrac = sd > 0 ? 1 - absorbed / sd : 1
            hullDamage = damage * remainingFrac * hullFactor
            t.shieldHitTime[fi] = time
            t.shieldFlash[fi] = 1
            sound(.shieldHit, at: t.position, gain: min(1, 0.35 + absorbed / 40))
            if t.shields[fi] <= 0.5 && cur > 0.5 {
                if t.isPlayer {
                    logMessage(.tactical, "\(facing.name) shields are down!", .critical, speak: "\(facing.name) shields down")
                } else if attacker?.isPlayer == true {
                    logMessage(.tactical, "Their \(facing.name.lowercased()) shield has collapsed!", .good)
                }
            }
        } else {
            hullDamage = damage * hullFactor
        }

        if let a = attacker { a.stats.damageDealt += absorbed + hullDamage }
        t.stats.damageTaken += absorbed + hullDamage

        guard hullDamage > 0.01 else { return }
        t.hull -= hullDamage
        t.lastHullHit = time
        damageSystemsFromHit(t, hullDamage: hullDamage, facing: facing, subsystem: subsystem)
        crewCasualties(t, hullDamage)
        if visualsEnabled {
            let dir = (source - t.position).normalized
            let impact = t.position + dir * (t.radius * 0.6)
            let n = Int(clamp(hullDamage / 3, 3, 14))
            for _ in 0..<n {
                let a = dir.angle + fx.range(-1.0, 1.0)
                particles.append(Particle(kind: .spark, position: impact,
                                          velocity: t.velocity + Vec2.polar(a, fx.range(60, 220)),
                                          life: fx.range(0.25, 0.6), size: fx.range(1, 2.2)))
            }
            effects.append(Effect(kind: .flash, position: impact, visual: .siegeTorpedo, duration: 0.3, size: 0.5))
            sound(.hullHit, at: t.position, gain: min(1, 0.4 + hullDamage / 40))
        }
        if t.isPlayer {
            shake = min(1.2, shake + hullDamage / 35)
        }
        if t.hull <= 0 {
            destroyShip(t, by: attacker, cause: .combat)
        }
    }

    func damageSystemsFromHit(_ t: Ship, hullDamage: Double, facing: Facing, subsystem: SubsystemTarget) {
        let size = clamp((300 / t.cls.maxHull).squareRoot(), 0.5, 1.4)
        var rolls = 1
        if hullDamage > 30 { rolls += 1 }
        if hullDamage > 60 { rolls += 1 }
        for _ in 0..<rolls {
            guard let idx = pickSystem(t, facing: facing, subsystem: subsystem) else { continue }
            damageSystem(t, index: idx, amount: hullDamage * dice.range(0.45, 0.95) * size)
        }
    }

    func pickSystem(_ t: Ship, facing: Facing, subsystem: SubsystemTarget) -> Int? {
        if subsystem != .hull && dice.chance(0.65) {
            let matches = t.systems.indices.filter { subsystem.matches(t.systems[$0].kind) && t.systems[$0].health > 0 }
            if !matches.isEmpty { return dice.pick(matches) }
        }
        var weights: [Double] = []
        var total = 0.0
        for sys in t.systems {
            var w: Double
            if let loc = sys.location {
                w = loc == facing ? 3.0 : 0.6
            } else {
                w = 1.0
            }
            if sys.kind == .reactor { w *= 0.45 }
            if sys.health <= 0 { w *= 0.3 }
            weights.append(w)
            total += w
        }
        guard total > 0 else { return nil }
        var r = dice.unit() * total
        for (i, w) in weights.enumerated() {
            r -= w
            if r <= 0 { return i }
        }
        return weights.count - 1
    }

    func damageSystem(_ t: Ship, kind: SystemKind, amount: Double) {
        if let i = t.index(of: kind) {
            damageSystem(t, index: i, amount: amount)
        }
    }

    func damageSystem(_ t: Ship, index i: Int, amount: Double) {
        let before = t.systems[i].health
        guard before > 0 else { return }
        let after = max(0, before - amount)
        t.systems[i].health = after
        let sys = t.systems[i]

        if t.isPlayer {
            if before >= 20 && after < 20 {
                logMessage(.damage, "\(sys.name) is offline!", .critical, speak: "\(sys.name) offline")
            } else if before - after >= 8 {
                logMessage(.damage, "\(sys.name) damaged — \(Int(after.rounded()))%.", .warning)
            }
        } else if before >= 20 && after < 20 && canSee(.allied, t) {
            logMessage(.tactical, "The \(t.name)'s \(sys.name.lowercased()) is down.", .good)
        }

        switch sys.kind {
        case .reactor:
            if after <= 0 && t.coreBreachTimer == nil && !t.coreEjected && t.isActive {
                t.coreBreachTimer = t.isPlayer && !t.autopilot ? 15 : 10
                if t.isPlayer {
                    logMessage(.engineering, "CORE BREACH IMMINENT! Fifteen seconds — repair the reactor or eject the core!", .critical,
                               speak: "Warning. Core breach imminent.")
                    sound(.coreBreach)
                } else if canSee(.allied, t) {
                    logMessage(.tactical, "The \(t.name)'s reactor is going critical — keep your distance!", .good, speak: "Enemy core breach")
                }
            }
        case .shieldGenerator:
            if before >= 15 && after < 15 && t.isPlayer {
                logMessage(.engineering, "Shield generator has failed — all shields are collapsing!", .critical, speak: "Shields failing")
            }
        default:
            break
        }
    }

    func crewCasualties(_ t: Ship, _ hullDamage: Double) {
        guard t.crew > 0 else { return }
        let density = Double(t.cls.crew) / t.cls.maxHull
        t.crewLossAccumulator += hullDamage * density * dice.range(0.05, 0.14)
        let lost = Int(t.crewLossAccumulator)
        if lost > 0 {
            t.crewLossAccumulator -= Double(lost)
            t.crew = max(0, t.crew - lost)
        }
    }

    // MARK: - Destruction

    func destroyShip(_ s: Ship, by attacker: Ship?, cause: DestroyCause) {
        guard s.alive else { return }
        s.alive = false
        s.hull = 0
        s.destroyedAt = time
        s.jumpCharging = false
        if let a = attacker, a.team != s.team { a.stats.kills += 1 }

        let big = cause == .coreBreach
        explosion(at: s.position, size: s.cls.length * (big ? 1.6 : 1.0), velocity: s.velocity, tint: tint(for: s))

        for o in ships where o.targetID == s.id {
            o.targetID = nil
            if o.helmMode != .manual { o.helmMode = .manual }
            if o.scanTargetID == s.id {
                o.scanTargetID = nil
                o.scanProgress = 0
            }
        }

        if s.isPlayer {
            logMessage(.command, "Abandon ship! The \(s.name) is breaking up!", .critical)
        } else {
            switch s.team {
            case .hostile:
                counters.enemiesDestroyed += 1
                let how = big ? "Her core has breached — the \(s.name) is gone!" : "The \(s.name) has been destroyed."
                logMessage(.tactical, how, .good, speak: "Target destroyed")
            case .allied:
                counters.alliesLost += 1
                logMessage(.tactical, "We've lost the \(s.name)!", .critical, speak: "We've lost the \(s.name)")
            case .neutral:
                logMessage(.tactical, "The \(s.name) has been destroyed.", .warning)
            }
        }
        script?.shipDestroyed(self, s)

        // Shockwave: core breaches are far more dangerous than a hull breakup.
        let radius = s.cls.length * (big ? 4.5 : 2.6)
        let maxDamage = big ? 90.0 : 30.0
        for o in ships where o.isActive && o.id != s.id {
            let d = o.position.distance(to: s.position)
            if d < radius {
                applyHit(target: o, attacker: nil, damage: maxDamage * (1 - d / radius),
                         shieldFactor: 1, hullFactor: 1, from: s.position, subsystem: .hull)
            }
        }
    }

    func explosion(at p: Vec2, size: Double, velocity v: Vec2, tint: Int) {
        guard visualsEnabled else { return }
        effects.append(Effect(kind: .explosion, position: p, duration: 1.2 + size / 70, size: size, tint: tint))
        effects.append(Effect(kind: .shockwave, position: p, duration: 0.8 + size / 120, size: size * 3.2, tint: tint))
        let n = Int(clamp(size * 1.3, 18, 120))
        for _ in 0..<n {
            let a = fx.angle()
            let spd = fx.range(15, 130) * (size / 40)
            particles.append(Particle(kind: .fire, position: p + Vec2.polar(a, fx.range(0, size * 0.25)),
                                      velocity: v * 0.4 + Vec2.polar(a, spd),
                                      life: fx.range(0.5, 1.5), size: fx.range(3, 8) * max(0.6, size / 45), tint: tint))
        }
        for _ in 0..<(n / 2) {
            let a = fx.angle()
            particles.append(Particle(kind: .spark, position: p, velocity: v * 0.3 + Vec2.polar(a, fx.range(120, 380)),
                                      life: fx.range(0.3, 0.9), size: fx.range(1, 2.5)))
        }
        for _ in 0..<Int(size / 5) {
            let a = fx.angle()
            particles.append(Particle(kind: .debris, position: p + Vec2.polar(a, fx.range(0, size * 0.2)),
                                      velocity: v * 0.6 + Vec2.polar(a, fx.range(20, 90)),
                                      life: fx.range(2.5, 5.0), size: fx.range(2, 5) * max(0.6, size / 50),
                                      rotation: fx.angle(), spin: fx.range(-4, 4)))
        }
        for _ in 0..<Int(size / 6) {
            particles.append(Particle(kind: .smoke, position: p + Vec2.polar(fx.angle(), fx.range(0, size * 0.3)),
                                      velocity: v * 0.3 + Vec2.polar(fx.angle(), fx.range(5, 25)),
                                      life: fx.range(1.5, 3.0), size: fx.range(6, 14) * max(0.6, size / 45)))
        }
        sound(size > 50 ? .explosionLarge : .explosionSmall, at: p)
        if let pl = player, pl.isActive {
            let d = pl.position.distance(to: p)
            if d < 900 { shake = min(1.2, shake + (size / 60) * (1 - d / 900)) }
        }
    }

    // MARK: - Collisions

    func resolveCollisions() {
        let active = ships.filter { $0.isActive }
        if active.count > 1 {
            for i in 0..<(active.count - 1) {
                let a = active[i]
                for j in (i + 1)..<active.count {
                    collide(a, active[j])
                }
            }
        }
        for s in active where !s.cls.isStation && s.isActive {
            for k in asteroids.indices {
                let rock = asteroids[k]
                let delta = s.position - rock.position
                let d = delta.length
                let minD = rock.radius + s.radius * 0.8
                guard d < minD && d > 0.001 else { continue }
                let n = delta / d
                s.position = rock.position + n * minD
                let closing = -s.velocity.dot(n)
                if closing > 20 && time - s.lastCollision > 0.5 {
                    s.lastCollision = time
                    s.velocity += n * (closing * 1.2)
                    s.speed *= 0.5
                    if s.isPlayer {
                        logMessage(.helm, "Collision with an asteroid!", .warning)
                    }
                    applyHit(target: s, attacker: nil, damage: closing * 0.2, shieldFactor: 1, hullFactor: 1,
                             from: rock.position, subsystem: .hull)
                }
            }
        }
    }

    func collide(_ a: Ship, _ b: Ship) {
        guard a.isActive, b.isActive else { return }
        let delta = b.position - a.position
        let d = delta.length
        let minD = (a.radius + b.radius) * 0.85
        guard d < minD && d > 0.001 else { return }
        let n = delta / d
        let overlap = minD - d
        let ma = a.cls.isStation ? 1e6 : a.cls.maxHull
        let mb = b.cls.isStation ? 1e6 : b.cls.maxHull
        let total = ma + mb
        if !a.cls.isStation { a.position -= n * (overlap * mb / total) }
        if !b.cls.isStation { b.position += n * (overlap * ma / total) }
        let closing = (a.velocity - b.velocity).dot(n)
        guard closing > 15, time - a.lastCollision > 0.6 || time - b.lastCollision > 0.6 else { return }
        a.lastCollision = time
        b.lastCollision = time
        let base = closing * 0.35
        let aRam = a.ai.mode == .ram
        let bRam = b.ai.mode == .ram
        let damageToB = base * (aRam ? 2.4 : 1.0) * (ma / total) * 2
        let damageToA = base * (bRam ? 2.4 : 1.0) * (mb / total) * 2 * (aRam ? 0.5 : 1)
        if !a.cls.isStation {
            a.velocity -= n * (closing * 0.6 * mb / total)
            a.speed *= 0.5
        }
        if !b.cls.isStation {
            b.velocity += n * (closing * 0.6 * ma / total)
            b.speed *= 0.5
        }
        if a.isPlayer || b.isPlayer {
            logMessage(.helm, "Collision! We've struck the \(a.isPlayer ? b.name : a.name)!", .critical, speak: "Collision")
        }
        applyHit(target: b, attacker: a, damage: damageToB, shieldFactor: 1, hullFactor: 1, from: a.position, subsystem: .hull)
        applyHit(target: a, attacker: b, damage: damageToA, shieldFactor: 1, hullFactor: 1, from: b.position, subsystem: .hull)
        if aRam { a.ai.mode = .engage }
        if bRam { b.ai.mode = .engage }
    }
}
