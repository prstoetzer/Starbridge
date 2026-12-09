// Commands.swift — orders from the captain's chair, and communications.

import Foundation

enum PlayerCommand {
    // Helm
    case setThrottle(Double)
    case adjustThrottle(Double)
    case allStop
    case fullAhead
    case setTurn(Double)              // -1 port … +1 starboard while a key is held
    case setCourse(Vec2)              // steer toward a point on the plot
    case pursue
    case orbit                        // press again to reverse direction
    case manualHelm
    case toggleEvasive
    case jump                         // charge, then engage

    // Tactical
    case selectTarget(ShipID?)
    case cycleTarget(forward: Bool)
    case targetNearest
    case setSubsystem(SubsystemTarget)
    case cycleSubsystem
    case fireBeams
    case fireTorpedo
    case fireTorpedoSpread
    case toggleAutoFire

    // Shields and engineering
    case reinforce(Facing?)
    case setPips(PowerChannel, Int)
    case preset(PowerPreset)
    case toggleOverload
    case ejectCore

    // Science, comms, damage control
    case scan
    case sensorSweep
    case hail
    case setRepairPriority(Int?)
}

extension Simulation {

    func perform(_ cmd: PlayerCommand) {
        guard let p = player, p.isActive, outcome == nil else { return }
        switch cmd {

        // MARK: Helm
        case .setThrottle(let v):
            p.throttle = clamp(v, 0, 1)
            if p.helmMode == .pursue { p.helmMode = .manual }
        case .adjustThrottle(let dv):
            p.throttle = clamp((p.throttle + dv) * 10, 0, 10).rounded() / 10
            if p.helmMode == .pursue { p.helmMode = .manual }
        case .allStop:
            p.throttle = 0
            if p.helmMode == .pursue { p.helmMode = .manual }
            logMessage(.helm, "All stop.", .info)
        case .fullAhead:
            p.throttle = 1
            if p.helmMode == .pursue { p.helmMode = .manual }
        case .setTurn(let v):
            if v != 0 {
                p.helmMode = .manual
                p.turnInput = clamp(v, -1, 1)
            } else if p.turnInput != 0 {
                p.turnInput = 0
                p.desiredHeading = p.heading
            }
        case .setCourse(let point):
            p.helmMode = .manual
            p.turnInput = 0
            p.desiredHeading = (point - p.position).angle
            p.courseMarker = point
            if p.throttle < 0.1 { p.throttle = 0.5 }
        case .pursue:
            guard let t = ship(p.targetID), t.isActive else {
                logMessage(.helm, "No target to pursue.", .warning)
                return
            }
            p.helmMode = .pursue
            p.courseMarker = nil
            logMessage(.helm, "Pursuit course, the \(t.name).", .info)
        case .orbit:
            guard let t = ship(p.targetID), t.isActive else {
                logMessage(.helm, "No target to circle.", .warning)
                return
            }
            if p.helmMode == .orbit {
                p.orbitDirection *= -1
                let side = p.orbitDirection > 0 ? "starboard" : "port"
                logMessage(.helm, "Reversing orbit — bringing our \(side) side to bear.", .info)
            } else {
                // Start circling with the target on whichever side it already lies.
                let rel = wrapAngle((t.position - p.position).angle - p.heading)
                p.orbitDirection = rel >= 0 ? 1 : -1
                p.helmMode = .orbit
                p.courseMarker = nil
                logMessage(.helm, "Circling the \(t.name) at beam range.", .info)
            }
        case .manualHelm:
            p.helmMode = .manual
            p.desiredHeading = p.heading
        case .toggleEvasive:
            p.evasive.toggle()
            logMessage(.helm, p.evasive ? "Evasive pattern engaged." : "Evasive pattern disengaged.", .info)
        case .jump:
            playerJump(p)

        // MARK: Tactical
        case .selectTarget(let id):
            selectTarget(p, id)
        case .cycleTarget(let forward):
            let contacts = ships.filter { $0.isActive && $0.id != p.id && canSee(.allied, $0) && $0.team == .hostile }
                .sorted { $0.position.distance(to: p.position) < $1.position.distance(to: p.position) }
            guard !contacts.isEmpty else {
                logMessage(.tactical, "No hostile contacts.", .info)
                return
            }
            let idx = contacts.firstIndex { $0.id == p.targetID }
            var next = 0
            if let i = idx {
                next = forward ? (i + 1) % contacts.count : (i - 1 + contacts.count) % contacts.count
            }
            selectTarget(p, contacts[next].id)
        case .targetNearest:
            if let t = nearestHostile(to: p) {
                selectTarget(p, t.id)
            } else {
                logMessage(.tactical, "No hostile contacts.", .info)
            }
        case .setSubsystem(let sub):
            setSubsystem(p, sub)
        case .cycleSubsystem:
            let all = SubsystemTarget.allCases
            let next = all[(p.subsystemTarget.rawValue + 1) % all.count]
            setSubsystem(p, next)
        case .fireBeams:
            guard let t = ship(p.targetID), t.isActive else {
                logMessage(.tactical, "No target selected.", .warning)
                return
            }
            if !isHostile(p, t) && t.team != .neutral {
                logMessage(.tactical, "That's a friendly ship, Captain!", .warning)
                return
            }
            if fireBeams(p, at: t) == 0 {
                logMessage(.tactical, beamExcuse(p, t), .info)
            }
        case .fireTorpedo, .fireTorpedoSpread:
            guard let t = ship(p.targetID), t.isActive else {
                logMessage(.tactical, "No target selected.", .warning)
                return
            }
            if !isHostile(p, t) && t.team != .neutral {
                logMessage(.tactical, "That's a friendly ship, Captain!", .warning)
                return
            }
            var spread = false
            if case .fireTorpedoSpread = cmd { spread = true }
            let n = fireTorpedoes(p, at: t, spread: spread)
            if n == 0 {
                logMessage(.tactical, torpedoExcuse(p, t), .info)
            } else if spread {
                logMessage(.tactical, "Torpedo spread away — \(n) fish in the water.", .info)
            }
        case .toggleAutoFire:
            p.autoFire.toggle()
            logMessage(.tactical, p.autoFire ? "Beams will fire automatically on the target." : "Beams on manual — fire on your order (F).", .info)

        // MARK: Shields and engineering
        case .reinforce(let f):
            p.reinforced = f
            if let f = f {
                logMessage(.tactical, "Reinforcing \(f.name.lowercased()) shields.", .info)
            } else {
                logMessage(.tactical, "Shields balanced.", .info)
            }
        case .setPips(let ch, let v):
            p.setPips(ch, v)
        case .preset(let preset):
            p.applyPreset(preset)
            let names: [PowerPreset: String] = [.balanced: "Power balanced.", .attack: "Power to weapons.",
                                                .defense: "Power to shields.", .speed: "Power to engines."]
            logMessage(.engineering, names[preset] ?? "Power redistributed.", .info)
        case .toggleOverload:
            if p.overload {
                p.overload = false
                logMessage(.engineering, "Overload disengaged.", .info)
            } else if p.overloadLockout {
                logMessage(.engineering, "Can't do it, Captain — the reactor needs to cool first.", .warning)
            } else if p.coreEjected || p.health(.reactor) < 0.25 {
                logMessage(.engineering, "The reactor's too badly damaged to overload.", .warning)
            } else {
                p.overload = true
                logMessage(.engineering, "Reactor overload engaged. Watch the heat, Captain.", .warning)
            }
        case .ejectCore:
            if p.coreBreachTimer != nil || p.health(.reactor) < 0.05 {
                ejectCore(p)
            } else {
                logMessage(.engineering, "The core is stable — ejecting it now would leave us on batteries.", .warning)
            }

        // MARK: Science, comms, damage control
        case .scan:
            guard let t = ship(p.targetID), t.isActive else {
                logMessage(.science, "Select a contact to scan.", .warning)
                return
            }
            if p.scanned.contains(t.id) {
                reportScan(t)
                return
            }
            if p.health(.sensors) < 0.2 {
                logMessage(.science, "Sensors are offline.", .warning)
                return
            }
            p.scanTargetID = t.id
            p.scanProgress = 0
            logMessage(.science, "Scanning the \(t.name)…", .info)
        case .sensorSweep:
            if !sensorSweep(p) {
                if p.health(.sensors) <= 0.2 {
                    logMessage(.science, "Sensors are too badly damaged for a sweep.", .warning)
                } else {
                    logMessage(.science, "Sweep emitters recharging — \(Int(p.sweepCooldown.rounded(.up))) seconds.", .info)
                }
            }
        case .hail:
            guard let t = ship(p.targetID), t.isActive else {
                logMessage(.comms, "No contact selected to hail.", .warning)
                return
            }
            hail(from: p, to: t)
        case .setRepairPriority(let idx):
            p.repairPriority = idx
            if let i = idx, i < p.systems.count {
                logMessage(.damage, "Repair crews prioritising the \(p.systems[i].name.lowercased()).", .info)
            }
        }
    }

    // MARK: - Helpers

    func selectTarget(_ p: Ship, _ id: ShipID?) {
        guard let id = id, let t = ship(id), t.isActive, t.id != p.id else {
            p.targetID = nil
            return
        }
        if p.targetID != id {
            p.targetID = id
            if p.helmMode != .manual { p.helmMode = .manual }
            if !p.scanned.contains(id) && p.subsystemTarget != .hull { p.subsystemTarget = .hull }
            let d = Int(p.position.distance(to: t.position))
            logMessage(.tactical, "Target: \(t.name), \(t.cls.displayName), range \(d).", .info)
        }
    }

    func setSubsystem(_ p: Ship, _ sub: SubsystemTarget) {
        if sub != .hull {
            guard let tid = p.targetID, p.scanned.contains(tid) else {
                logMessage(.tactical, "We need a completed scan before we can target their systems. (C to scan)", .warning)
                p.subsystemTarget = .hull
                return
            }
        }
        p.subsystemTarget = sub
        logMessage(.tactical, sub == .hull ? "Targeting hull." : "Targeting their \(sub.label.lowercased()).", .info)
    }

    func beamExcuse(_ p: Ship, _ t: Ship) -> String {
        let beams = p.weapons.filter { $0.spec.isBeam }
        if beams.allSatisfy({ !p.weaponOperational($0) }) { return "All beam arrays are offline." }
        if p.pips[PowerChannel.weapons.rawValue] == 0 { return "Weapons have no power." }
        let d = p.position.distance(to: t.position)
        if beams.allSatisfy({ d > $0.spec.range }) { return "Target is out of beam range." }
        if beams.allSatisfy({ !p.inArc($0, point: t.position) }) { return "No beam array bears on the target — bring us about." }
        if !lineOfSight(p.position, t.position) { return "No clear line of fire." }
        return "Beam arrays are recharging."
    }

    func torpedoExcuse(_ p: Ship, _ t: Ship) -> String {
        let launchers = p.weapons.filter { $0.spec.kind == .torpedo }
        if launchers.isEmpty { return "We carry no torpedoes." }
        if launchers.allSatisfy({ !$0.hasAmmo }) { return "Torpedo magazines are empty." }
        if launchers.allSatisfy({ !p.weaponOperational($0) }) { return "Torpedo launchers are offline." }
        let d = p.position.distance(to: t.position)
        if launchers.allSatisfy({ d > $0.spec.range }) { return "Target is beyond torpedo range." }
        if launchers.allSatisfy({ !p.inArc($0, point: t.position) }) { return "Torpedoes fire straight ahead or astern — bring the target into a launcher's arc." }
        return "Torpedo tubes are reloading."
    }

    func playerJump(_ p: Ship) {
        if p.jumpCharge >= 1 {
            logMessage(.helm, "Engaging jump drive!", .warning)
            performJump(p)
            return
        }
        if p.jumpCharging {
            p.jumpCharging = false
            p.jumpCharge = 0
            logMessage(.helm, "Jump charge cancelled.", .info)
            return
        }
        guard p.cls.hasJumpDrive else { return }
        if p.health(.jumpDrive) < 0.5 {
            logMessage(.helm, "The jump drive is too badly damaged.", .warning)
            return
        }
        if inNebula(p.position) {
            logMessage(.helm, "We can't form a jump field inside the nebula.", .warning)
            return
        }
        if p.coreBreachTimer != nil {
            logMessage(.helm, "Not with the core breaching!", .warning)
            return
        }
        p.jumpCharging = true
        p.jumpCharge = 0
        sound(.jumpCharge)
        logMessage(.helm, "Charging jump drive. Press J again to engage once it's ready.", .warning)
    }

    // MARK: - Communications

    func hail(from s: Ship, to t: Ship) {
        guard s.hailCooldown <= 0 else {
            logMessage(.comms, "Still waiting on our last hail, Captain.", .info)
            return
        }
        s.hailCooldown = 8
        sound(.hail)
        if t.team == .allied {
            logMessage(.comms, "Channel open to the \(t.name).", .info)
            pendingHails.append(PendingHail(fromID: s.id, toID: t.id, timer: 1.0))
            return
        }
        logMessage(.comms, "Hailing the \(t.name)…", .info)
        pendingHails.append(PendingHail(fromID: s.id, toID: t.id, timer: dice.range(1.2, 2.2)))
    }

    func processHails(_ dt: Double) {
        guard !pendingHails.isEmpty else { return }
        var remaining: [PendingHail] = []
        for var h in pendingHails {
            h.timer -= dt
            if h.timer <= 0 {
                resolveHail(h)
            } else {
                remaining.append(h)
            }
        }
        pendingHails = remaining
    }

    func resolveHail(_ h: PendingHail) {
        guard let s = ship(h.fromID), let t = ship(h.toID), t.isActive else { return }
        if t.surrendered {
            say(t, "We've already struck our colours. We're not going anywhere.")
            return
        }
        if t.team == .allied {
            say(t, dice.pick(Dialogue.alliedReplies))
            return
        }
        let mine = activeAllies().count
        let theirs = activeHostiles().count
        switch t.cls.faction {
        case .corsair:
            var p = 0.05
            if t.hullFraction < 0.6 { p += (0.6 - t.hullFraction) * 1.6 }
            if mine > theirs { p += 0.15 }
            if t.coreEjected || t.health(.engines) < 0.2 { p += 0.25 }
            if dice.chance(p) {
                surrender(t, voluntary: false)
            } else {
                say(t, dice.pick(Dialogue.corsairRefusals))
            }
        case .kharsk:
            say(t, dice.pick(Dialogue.kharskTaunts))
            if t.hullFraction < 0.3 && !t.ai.ramAttempted && dice.chance(0.45) {
                t.ai.ramAttempted = true
                t.ai.mode = .ram
                t.targetID = s.id
                logMessage(.tactical, "The \(t.name) is coming about — she's going to ram us!", .critical, speak: "Collision course")
            }
        case .veyl:
            say(t, dice.pick(Dialogue.veylLines))
            if t.hullFraction < 0.4 && t.ai.mode != .retreat && t.cls.hasJumpDrive {
                beginRetreat(t)
            }
        case .drone:
            logMessage(.comms, "No response, Captain. It's an automated target drone.", .info)
        case .civilian, .compact:
            say(t, "Channel open. What do you need?")
        }
    }

    func say(_ t: Ship, _ line: String) {
        logMessage(.comms, "\(t.name): “\(line)”", .transmission)
    }

    func surrender(_ t: Ship, voluntary: Bool) {
        guard !t.surrendered, t.isActive else { return }
        t.surrendered = true
        t.team = .neutral
        t.targetID = nil
        t.jumpCharging = false
        t.evasive = false
        t.throttle = 0
        t.reinforced = nil
        t.ai.mode = .idle
        for i in t.weapons.indices {
            t.weapons[i].burstLeft = 0
        }
        if t.shroud != .off {
            t.shroud = .off
        }
        counters.enemiesSurrendered += 1
        say(t, dice.pick(voluntary ? Dialogue.corsairPleas : Dialogue.corsairSurrenders))
        logMessage(.command, "The \(t.name) has surrendered. Her weapons are powered down.", .good, speak: "The enemy has surrendered")
        for o in ships where o.team == .allied && o.targetID == t.id && !o.isPlayer {
            o.targetID = nil
        }
        script?.shipSurrendered(self, t)
    }
}

enum Dialogue {
    static let kharskTaunts = [
        "You hail us like a merchant haggling over grain. Fight, Compact!",
        "The Hegemony does not bargain with prey.",
        "Your hull will hang in my clan-hall before the night watch.",
        "Surrender? We were about to offer you the same courtesy. Briefly.",
        "Speak again and I will aim for your bridge.",
        "Words are for the weak. Show me your guns."
    ]
    static let veylLines = [
        "You are speaking to a shadow, Captain. Shadows do not negotiate.",
        "We have watched your kind for a long time. We will watch you burn.",
        "This conversation is not happening.",
        "Withdraw. This is the only warning the Ascendancy gives.",
        "You see so little, and you speak so much."
    ]
    static let corsairRefusals = [
        "Ha! Nice try, Compact. That hull of yours is worth a fortune.",
        "Surrender? We're just getting warmed up!",
        "Tell you what — dump your cargo and we'll call it even.",
        "Sorry, can't hear you over the sound of my missiles."
    ]
    static let corsairSurrenders = [
        "Alright, alright! Powering down weapons — don't shoot!",
        "We yield! Cut the beams, we're done!",
        "Fine! You win. Try not to enjoy it too much."
    ]
    static let corsairPleas = [
        "Mayday, mayday — we yield! We yield! Hold your fire!",
        "Enough! We're striking our colours. Please, no more."
    ]
    static let alliedReplies = [
        "Reading you, Captain. We're with you.",
        "Standing by. Give the word.",
        "Good to hear your voice. Let's finish this."
    ]
}
