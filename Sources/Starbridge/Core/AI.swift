// AI.swift — computer captains. Each faction fights differently:
//   Compact (line)    hold beam range, circle the target, rotate fresh shields
//   Kharsk (joust)    prow-first attack runs, break away, come about; may ram
//   Veyl (ambush)     stalk under the shroud, strike from astern, fade away
//   Corsairs (kite)   stand off at missile range and harass
// The player's own ship uses the same code when autopilot is on.

import Foundation

extension Simulation {

    func aiUpdate(_ s: Ship, _ dt: Double) {
        if s.surrendered || s.team == .neutral {
            s.throttle = 0
            s.evasive = false
            return
        }
        s.ai.thinkTimer -= dt
        if s.ai.thinkTimer <= 0 {
            let interval = s.team == .hostile ? difficulty.thinkInterval : 0.3
            s.ai.thinkTimer = interval * dice.range(0.8, 1.2)
            aiThink(s)
        }
        aiSteer(s, dt)
        aiFire(s, dt)
    }

    // MARK: - Decisions

    func aiThink(_ s: Ship) {
        switch s.ai.doctrine {
        case .freighter:
            return
        case .station:
            thinkStation(s)
            return
        case .drone:
            return
        default:
            break
        }

        if s.ai.mode == .engage || s.ai.mode == .idle {
            if s.ai.retreatAt > 0 && s.hullFraction < s.ai.retreatAt && s.cls.hasJumpDrive
                && s.health(.jumpDrive) >= 0.5 {
                beginRetreat(s)
            } else if s.cls.faction == .kharsk && s.hullFraction < 0.22 && !s.ai.ramAttempted {
                s.ai.ramAttempted = true
                if dice.chance(difficulty == .ensign ? 0.25 : 0.5), let t = ship(s.targetID), t.isCombatant {
                    s.ai.mode = .ram
                    if canSee(.allied, s) {
                        let who = t.isPlayer ? "us" : "the \(t.name)"
                        logMessage(.tactical, "The \(s.name) has turned onto a collision course with \(who)!", .critical,
                                   speak: "Collision course")
                    }
                }
            }
        }

        if s.ai.mode == .retreat {
            if s.cls.hasShroud && s.shroud == .off { engageShroud(s) }
            s.applyPreset(.speed)
            s.reinforced = .aft
            return
        }

        let keepRamTarget = s.ai.mode == .ram && (ship(s.targetID)?.isCombatant ?? false)
        if s.ai.lockedTarget, let t = ship(s.targetID), !t.isCombatant {
            s.ai.lockedTarget = false
        }
        if !keepRamTarget && !s.ai.lockedTarget {
            s.targetID = chooseTarget(s)?.id
        }
        guard let t = ship(s.targetID), t.isActive else {
            if s.ai.mode == .ram { s.ai.mode = .engage }
            if s.ai.mode == .engage { s.ai.mode = .idle }
            if s.pips != PowerPreset.balanced.pips && s.ai.lastPreset != .balanced {
                s.applyPreset(.balanced)
                s.ai.lastPreset = .balanced
            }
            s.reinforced = nil
            s.evasive = false
            return
        }
        if s.ai.mode == .idle { s.ai.mode = .engage }

        // Sensors and targeting
        let smart = s.team == .allied || difficulty != .ensign
        if s.scanTargetID == nil && !s.scanned.contains(t.id) && (s.team == .allied || difficulty == .admiral) {
            s.scanTargetID = t.id
        }
        s.subsystemTarget = (smart && s.scanned.contains(t.id)) ? aiPickSubsystem(s, t) : .hull

        aiPower(s, t)
        if smart {
            s.reinforced = s.facing(toward: t.position)
        }

        let dist = s.position.distance(to: t.position)
        if s.ai.doctrine == .line || s.ai.doctrine == .escort || s.ai.doctrine == .kite {
            let exposed = s.facing(toward: t.position)
            s.evasive = smart && s.shieldFraction(exposed) < 0.3 && dist < 650
        }

        if s.cls.hasShroud { aiShroud(s, t) }

        if s.cls.faction == .corsair && s.team == .hostile && s.hullFraction < 0.25
            && activeAllies().count >= activeHostiles().count && dice.chance(0.04) {
            surrender(s, voluntary: true)
        }
    }

    func beginRetreat(_ s: Ship) {
        s.ai.mode = .retreat
        s.jumpCharging = true
        s.evasive = true
        if s.cls.hasShroud { engageShroud(s) }
        if s.team == .hostile && canSee(.allied, s) {
            logMessage(.tactical, "The \(s.name) is breaking off — she's charging her jump drive!", .warning)
        }
    }

    func chooseTarget(_ s: Ship) -> Ship? {
        var best: Ship? = nil
        var bestScore = -Double.infinity
        let ward = ship(s.ai.guardID)
        for o in ships where o.isCombatant && isHostile(s, o) && canSee(s.team, o) {
            let d = s.position.distance(to: o.position)
            var score = -d
            if o.id == s.targetID { score += 400 }
            if s.ai.preferTargets.contains(o.cls.id) { score += 1400 }
            if o.isPlayer { score += 250 }
            score += (1 - o.hullFraction) * 300
            if let w = ward, w.isActive {
                score -= o.position.distance(to: w.position) * 0.7
            }
            if score > bestScore {
                bestScore = score
                best = o
            }
        }
        return best
    }

    func nearestHostile(to s: Ship) -> Ship? {
        var best: Ship? = nil
        var bestD = Double.infinity
        for o in ships where o.isCombatant && isHostile(s, o) && canSee(s.team, o) {
            let d = s.position.distance(to: o.position)
            if d < bestD {
                bestD = d
                best = o
            }
        }
        return best
    }

    func aiPickSubsystem(_ s: Ship, _ t: Ship) -> SubsystemTarget {
        if t.cls.hasShroud { return .sensors }
        if t.ai.mode == .retreat || t.jumpCharging { return .engines }
        if !t.cls.hasWeapons { return .engines }
        return t.hullFraction < 0.4 ? .reactor : .weapons
    }

    func aiPower(_ s: Ship, _ t: Ship) {
        let smartPower = s.team == .allied || difficulty.smartPower
        guard smartPower else {
            if s.ai.lastPreset != .balanced {
                s.applyPreset(.balanced)
                s.ai.lastPreset = .balanced
            }
            return
        }
        let dist = s.position.distance(to: t.position)
        let exposed = s.facing(toward: t.position)
        let shieldFrac = s.shieldFraction(exposed)
        let preset: PowerPreset
        if s.ai.mode == .ram {
            preset = .speed
        } else if shieldFrac < 0.35 {
            preset = .defense
        } else if dist > s.maxWeaponRange * 1.3 {
            preset = .speed
        } else {
            preset = .attack
        }
        if s.ai.lastPreset != preset || s.allocatedPips > s.availablePips {
            s.applyPreset(preset)
            s.ai.lastPreset = preset
        }
    }

    func aiShroud(_ s: Ship, _ t: Ship) {
        let dist = s.position.distance(to: t.position)
        let lanceReady = s.weapons.contains { $0.spec.kind == .lance && $0.isReady && s.weaponOperational($0) }
        switch s.shroud {
        case .off:
            let exposed = s.facing(toward: t.position)
            let weak = s.shieldFraction(exposed) < 0.45
            if (!lanceReady && time - s.lastFired > 3.5 && dist > 260) || (weak && dist > 320) {
                engageShroud(s)
            }
        case .on:
            if lanceReady && dist < 560 && s.ai.ambushReady {
                disengageShroud(s)
            }
        default:
            break
        }
    }

    func thinkStation(_ s: Ship) {
        if let t = ship(s.targetID), t.isCombatant, canSee(s.team, t),
           s.position.distance(to: t.position) < 1100 {
            s.reinforced = s.facing(toward: t.position)
            return
        }
        s.targetID = nearestHostile(to: s)?.id
        if let t = ship(s.targetID) {
            s.reinforced = s.facing(toward: t.position)
            if !s.scanned.contains(t.id) && s.scanTargetID == nil { s.scanTargetID = t.id }
        } else {
            s.reinforced = nil
        }
    }

    // MARK: - Steering

    func aiSteer(_ s: Ship, _ dt: Double) {
        switch s.ai.doctrine {
        case .station:
            return
        case .freighter:
            steerFreighter(s)
            avoidObstacles(s)
            return
        case .drone:
            steerDrone(s)
            avoidObstacles(s)
            return
        default:
            break
        }

        if s.ai.mode == .retreat {
            if let threat = nearestHostile(to: s) {
                s.desiredHeading = (s.position - threat.position).angle
            }
            if let n = nebulae.first(where: { s.position.distance(to: $0.center) < $0.radius }) {
                s.desiredHeading = (s.position - n.center).angle
            }
            s.throttle = 1
            avoidObstacles(s)
            if !s.jumpCharging && s.health(.jumpDrive) >= 0.5 && !inNebula(s.position) && s.coreBreachTimer == nil {
                s.jumpCharging = true
            }
            return
        }

        guard let t = ship(s.targetID), t.isActive else {
            if let w = ship(s.ai.guardID), w.isActive {
                steerToward(s, w.position, arriveRadius: 260)
            } else if let home = s.ai.homePosition {
                steerToward(s, home, arriveRadius: 200)
            } else if let pl = player, pl.isActive, pl.id != s.id {
                // Escorts keep station on the captain; hunters close on where they last heard us.
                let allied = s.team == .allied
                steerToward(s, pl.position, arriveRadius: allied ? 320 : 150)
                s.throttle = min(s.throttle, allied ? 0.8 : 0.55)
            } else {
                s.throttle = 0.35
            }
            s.evasive = false
            avoidObstacles(s)
            return
        }

        if s.ai.mode == .ram {
            let aim = interceptPoint(shooter: s.position, target: t.position, targetVelocity: t.velocity,
                                     projectileSpeed: max(50, s.effectiveMaxSpeed))
            s.desiredHeading = (aim - s.position).angle
            s.throttle = 1
            s.evasive = false
            return
        }

        switch s.ai.doctrine {
        case .joust:
            steerJoust(s, t, dt)
        case .ambush:
            steerAmbush(s, t, dt)
        case .kite:
            steerKite(s, t, dt)
        default:
            steerLine(s, t, dt)
        }
        avoidObstacles(s)
    }

    func steerLine(_ s: Ship, _ t: Ship, _ dt: Double) {
        let R = s.bestBeamRange * 0.62
        let dist = s.position.distance(to: t.position)
        if dist > R * 1.8 {
            steerPursue(s, t)
            s.throttle = 1
        } else {
            s.ai.flipTimer -= dt
            let exposed = s.facing(toward: t.position)
            if (s.shieldFraction(exposed) < 0.3 && s.ai.flipTimer <= 0) || s.ai.flipTimer < -25 {
                s.orbitDirection *= -1
                s.ai.flipTimer = 8
            }
            steerOrbit(s, t, range: R)
            s.throttle = 0.75
        }
        if s.ai.doctrine == .escort, let w = ship(s.ai.guardID), w.isActive,
           s.position.distance(to: w.position) > 1400 {
            steerToward(s, w.position, arriveRadius: 400)
        }
    }

    func steerJoust(_ s: Ship, _ t: Ship, _ dt: Double) {
        let dist = s.position.distance(to: t.position)
        s.ai.phaseTimer -= dt
        if s.ai.phase == 0 {
            // Attack run: point the armoured prow and the cannons at the target.
            let aim = interceptPoint(shooter: s.position, target: t.position, targetVelocity: t.velocity, projectileSpeed: 650)
            s.desiredHeading = (aim - s.position).angle
            s.throttle = dist > 500 ? 1.0 : 0.75
            s.evasive = false
            let rel = abs(wrapAngle((t.position - s.position).angle - s.heading))
            let tooClose = dist < 150 + t.radius
            let overshot = dist < 380 && rel > deg(100)
            if tooClose || overshot {
                s.ai.phase = 1
                s.ai.phaseTimer = dice.range(1.8, 3.0)
                s.ai.breakHeading = s.heading + dice.sign() * dice.range(deg(50), deg(95))
            }
        } else {
            // Break away, then come about for another run.
            s.desiredHeading = s.ai.breakHeading
            s.throttle = 1
            s.evasive = difficulty != .ensign && s.team == .hostile
            if (s.ai.phaseTimer <= 0 && dist > 420) || s.ai.phaseTimer < -6 {
                s.ai.phase = 0
                s.evasive = false
            }
        }
    }

    func steerAmbush(_ s: Ship, _ t: Ship, _ dt: Double) {
        let dist = s.position.distance(to: t.position)
        let lanceReady = s.weapons.contains { $0.spec.kind == .lance && $0.isReady && s.weaponOperational($0) }
        if s.shroud == .on || s.shroud == .engaging {
            // Stalk: slip in astern of the target.
            let astern = t.position - Vec2.polar(t.heading, 380)
            steerToward(s, astern, arriveRadius: 60)
            s.throttle = max(s.throttle, 0.85)
            s.ai.ambushReady = astern.distance(to: s.position) < 260 || dist < 360
            s.evasive = false
            return
        }
        s.ai.ambushReady = false
        let canReshroud = s.cls.hasShroud && s.health(.shroud) >= 0.5
        if lanceReady || !canReshroud {
            if canReshroud {
                s.desiredHeading = (t.position - s.position).angle
                s.throttle = dist > 480 ? 0.8 : 0.35
            } else {
                steerLine(s, t, dt)
            }
        } else {
            // Spent: turn away and fade back under the shroud.
            s.desiredHeading = wrapAngle((s.position - t.position).angle + s.orbitDirection * deg(35))
            s.throttle = 1
        }
    }

    func steerKite(_ s: Ship, _ t: Ship, _ dt: Double) {
        let dist = s.position.distance(to: t.position)
        let bearing = (t.position - s.position).angle
        if dist < 650 {
            s.desiredHeading = wrapAngle(bearing + .pi + s.orbitDirection * deg(30))
            s.throttle = 1
        } else if dist > 1100 {
            steerPursue(s, t)
            s.throttle = 1
        } else {
            steerOrbit(s, t, range: 850)
            s.throttle = 0.85
        }
    }

    func steerFreighter(_ s: Ship) {
        if let wp = s.ai.waypoints.first {
            if s.position.distance(to: wp) < 150 && s.ai.waypoints.count > 1 {
                s.ai.waypoints.removeFirst()
            }
            if let next = s.ai.waypoints.first {
                s.desiredHeading = (next - s.position).angle
            }
            s.throttle = 1
        } else {
            s.throttle = 0.2
        }
        if let h = nearestHostile(to: s), h.position.distance(to: s.position) < 600 {
            s.evasive = true
            s.applyPreset(.defense)
        } else {
            s.evasive = false
        }
    }

    func steerDrone(_ s: Ship) {
        let home = s.ai.homePosition ?? s.position
        if s.ai.waypoints.isEmpty || s.position.distance(to: s.ai.waypoints[0]) < 60 {
            s.ai.waypoints = [home + Vec2.polar(dice.angle(), dice.range(60, 320))]
        }
        steerToward(s, s.ai.waypoints[0], arriveRadius: 40)
        s.throttle = min(s.throttle, 0.55)
    }

    func avoidObstacles(_ s: Ship) {
        let look = max(140, s.speed * 1.6)
        let ahead = s.position + Vec2.polar(s.desiredHeading, look)
        for a in asteroids where segmentIntersectsCircle(s.position, ahead, center: a.position, radius: a.radius + s.radius + 18) {
            let toA = a.position - s.position
            let side: Double = toA.cross(Vec2.polar(s.desiredHeading)) > 0 ? 1 : -1
            s.desiredHeading = wrapAngle(s.desiredHeading + side * deg(50))
            break
        }
        let d = s.position.length
        if d > boundary * 0.9 {
            let home = (Vec2.zero - s.position).angle
            let w = clamp((d - boundary * 0.9) / (boundary * 0.1), 0, 1)
            s.desiredHeading = wrapAngle(s.desiredHeading + wrapAngle(home - s.desiredHeading) * w)
        }
    }

    // MARK: - Fire control

    func aiFire(_ s: Ship, _ dt: Double) {
        guard s.shroud == .off, !s.surrendered else { return }
        s.ai.torpedoTimer -= dt
        var primary: Ship? = nil
        if let t = ship(s.targetID), t.isCombatant, isHostile(s, t), canSee(s.team, t) {
            primary = t
        }
        for wi in s.weapons.indices {
            let w = s.weapons[wi]
            guard w.isReady, s.weaponOperational(w) else { continue }
            var target: Ship? = nil
            if let p = primary, canFire(s, wi, at: p) {
                target = p
            } else if w.spec.isBeam || w.spec.kind == .pulse {
                target = alternateTarget(s, wi)
            }
            guard let t = target else { continue }
            switch w.spec.kind {
            case .beam, .lance, .pulse, .missile:
                fireWeapon(s, wi, at: t)
            case .torpedo:
                if s.ai.torpedoTimer <= 0 && shouldLaunchTorpedo(s, t) {
                    if difficulty == .admiral && s.team == .hostile && w.readyTubes > 1 {
                        fireTorpedoes(s, at: t, spread: true)
                    } else {
                        fireWeapon(s, wi, at: t)
                    }
                    let base = s.team == .hostile ? difficulty.torpedoInterval : 3.5
                    s.ai.torpedoTimer = base * dice.range(0.8, 1.3)
                }
            }
        }
    }

    func shouldLaunchTorpedo(_ s: Ship, _ t: Ship) -> Bool {
        if t.cls.isStation { return true }
        let d = s.position.distance(to: t.position)
        let frac = t.shieldFraction(t.facing(toward: s.position))
        if frac < 0.5 { return true }
        if d < 700 { return dice.chance(0.5) }
        return dice.chance(0.15)
    }

    func alternateTarget(_ s: Ship, _ wi: Int) -> Ship? {
        var best: Ship? = nil
        var bestD = Double.infinity
        for o in ships where o.isCombatant && isHostile(s, o) && canSee(s.team, o) {
            let d = s.position.distance(to: o.position)
            if d < bestD && canFire(s, wi, at: o) {
                best = o
                bestD = d
            }
        }
        return best
    }
}
