// Scenarios.swift — mission definitions, scripts and the skirmish generator.

import Foundation

struct ScenarioInfo: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let briefing: String
    let objectives: [String]
    let forces: String
    let tip: String
    let makeScript: () -> ScenarioScript
}

protocol ScenarioScript: AnyObject {
    func setup(_ sim: Simulation)
    func update(_ sim: Simulation, dt: Double)
    func evaluate(_ sim: Simulation) -> Outcome?
    func playerJumped(_ sim: Simulation) -> Outcome
    func shipDestroyed(_ sim: Simulation, _ ship: Ship)
    func shipDeparted(_ sim: Simulation, _ ship: Ship)
    func shipSurrendered(_ sim: Simulation, _ ship: Ship)
}

class ScenarioScriptBase: ScenarioScript {
    var elapsed: Double = 0

    func setup(_ sim: Simulation) {}

    func update(_ sim: Simulation, dt: Double) {
        elapsed += dt
    }

    func evaluate(_ sim: Simulation) -> Outcome? { nil }

    func playerJumped(_ sim: Simulation) -> Outcome {
        Outcome(kind: .withdrawal, title: "TACTICAL WITHDRAWAL",
                detail: "You jumped clear before the battle was decided. Ship and crew live to fight another day.")
    }

    func shipDestroyed(_ sim: Simulation, _ ship: Ship) {}
    func shipDeparted(_ sim: Simulation, _ ship: Ship) {}
    func shipSurrendered(_ sim: Simulation, _ ship: Ship) {}

    // Shared helpers

    func victory(_ detail: String) -> Outcome {
        Outcome(kind: .victory, title: "VICTORY", detail: detail)
    }

    func defeat(_ title: String, _ detail: String) -> Outcome {
        Outcome(kind: .defeat, title: title, detail: detail)
    }

    func heading(from a: Vec2, to b: Vec2) -> Double {
        (b - a).angle
    }

    @discardableResult
    func spawnHostile(_ sim: Simulation, _ cls: ShipClass, _ name: String, at p: Vec2, facing target: Vec2,
                      doctrine: Doctrine, arrive: Bool = false) -> Ship {
        let s = sim.spawn(cls, name: name, team: .hostile, at: p, heading: heading(from: p, to: target), doctrine: doctrine)
        if arrive { sim.arrive(s) }
        return s
    }

    func doctrine(for faction: Faction) -> Doctrine {
        switch faction {
        case .kharsk: return .joust
        case .veyl: return .ambush
        case .corsair: return .kite
        default: return .line
        }
    }
}

// MARK: - Mission list

enum ScenarioLibrary {
    static let campaign: [ScenarioInfo] = [
        ScenarioInfo(
            id: "shakedown", title: "Shakedown", subtitle: "Training · Halvard Gunnery Range",
            briefing: """
            The Lodestar is fresh out of refit, and the yard crews swear the new beam arrays are perfectly tuned. Prove it.

            Three target drones are loose on the Halvard Range. Destroy them, and get a feel for your ship: how she turns, how her shields hold, and how quickly the arrays recharge when you feed them power.

            The range is supposed to be closed to traffic. Supposed to be.
            """,
            objectives: ["Destroy three target drones", "Expect the unexpected"],
            forces: "MCS Lodestar — Sentinel-class cruiser",
            tip: "Click a contact (or press T) to target it. Beams fire on their own whenever the target is inside an arc.",
            makeScript: { ShakedownScript() }
        ),
        ScenarioInfo(
            id: "border", title: "Border Incident", subtitle: "Patrol · Tessaly Shoals",
            briefing: """
            Two Kharsk raiders have slipped across the border and are using the Tessaly Shoals as cover while they pick off ore haulers.

            Kharsk captains fight prow-first. Their forward shields are the thickest in the Drift, and their sterns are thin. Don't trade blows bow to bow — make them turn, and hit them where it hurts.
            """,
            objectives: ["Destroy or drive off both raiders"],
            forces: "MCS Lodestar — Sentinel-class cruiser",
            tip: "Raiders charge, fire, and break away. Turn to keep a fresh shield toward them, and punish their sterns as they pass.",
            makeScript: { BorderIncidentScript() }
        ),
        ScenarioInfo(
            id: "convoy", title: "Convoy Run", subtitle: "Escort · Coriel Corridor",
            briefing: """
            Three bulk haulers are carrying medical supplies and reactor parts to the Coriel colonies. Corsair crews have been hitting this corridor for weeks, and they will go straight for the freighters.

            Keep the convoy alive until it reaches the jump beacon. The haulers can take a little punishment, but not much — and they cannot fight back.
            """,
            objectives: ["Get at least two freighters to the jump beacon", "Losing two freighters fails the mission"],
            forces: "MCS Lodestar — Sentinel-class cruiser; three Mule-class freighters",
            tip: "Corsairs like to fight at missile range. Close fast, stay between them and the convoy, and hail damaged corsairs (H) — they often give up.",
            makeScript: { ConvoyScript() }
        ),
        ScenarioInfo(
            id: "shoal", title: "Shadows in the Shoal", subtitle: "Hunt · Ishara Nebula",
            briefing: """
            Three survey ships have vanished in the Ishara Nebula. Their last transmissions mention sensor ghosts, then nothing.

            Command believes a Veyl stalker group is hunting there. Veyl ships hide under shrouds that blind our sensors, but they must drop the shroud to fire, and their shields take a moment to come back when they do. Inside the nebula, sensors are short-sighted and shields recharge slowly.

            Find them before they find you.
            """,
            objectives: ["Destroy or drive off the Veyl ships"],
            forces: "MCS Lodestar — Sentinel-class cruiser",
            tip: "Press B for a sensor sweep: it reveals shrouded ships nearby for six seconds. Hit them the moment they drop their shroud.",
            makeScript: { ShoalScript() }
        ),
        ScenarioInfo(
            id: "lastlight", title: "Last Light", subtitle: "Defense · Outpost Vigil",
            briefing: """
            Kharsk war-clans are converging on Outpost Vigil, the Compact's last listening post on the Harrow frontier. A relief fleet is a little over three minutes out.

            Until it arrives, the outpost, your ship and the frigate Halcyon are all that stand between the clans and three hundred people. Vigil's defense arrays can see off a raider on their own. Not a war-clan.
            """,
            objectives: ["Keep Outpost Vigil intact until the relief fleet arrives"],
            forces: "MCS Lodestar — Sentinel-class cruiser; MCS Halcyon — Kite-class frigate; Outpost Vigil",
            tip: "Raiders that make runs on the outpost turn their sterns to you. Make them pay for it.",
            makeScript: { LastLightScript() }
        ),
        ScenarioInfo(
            id: "calder", title: "Calder's Reach", subtitle: "Fleet Action",
            briefing: """
            Intelligence never thought it would see this: a Kharsk war-band and a Veyl cruiser operating together, massing at Calder's Reach.

            You have the battlecruiser Ardent and two escorts. The Bastion-class is slow to turn but carries heavy arrays on every side. Expect the Kharsk to come straight at you while the Veyl ship strikes from the nebula.
            """,
            objectives: ["Destroy or drive off every enemy ship"],
            forces: "MCS Ardent — Bastion-class battlecruiser; MCS Clarion — Sentinel-class cruiser; MCS Halcyon — Kite-class frigate",
            tip: "The Bastion turns too slowly to joust. Use its broadsides, and lean on overload (O) when the heat allows.",
            makeScript: { FleetActionScript() }
        ),
        ScenarioInfo(
            id: "tyrant", title: "The Iron Tyrant", subtitle: "Dreadnought Hunt · Gravemaker",
            briefing: """
            The Tyrant-class dreadnought Gravemaker has burned three Compact colonies. Now she is coming for a fourth, with two raiders as escort.

            Her forward guns would shred the Lodestar in a straight fight. Her flanks and stern are another story — dreadnoughts turn like moons. With the frigate Halcyon at your side, get behind her and stay there.
            """,
            objectives: ["Destroy the dreadnought KHS Gravemaker"],
            forces: "MCS Lodestar — Sentinel-class cruiser; MCS Halcyon — Kite-class frigate",
            tip: "Scan the Gravemaker (C), then target her engines (V) to slow her — or her reactor, if you're feeling bold. A breaching core takes everything nearby with it.",
            makeScript: { IronTyrantScript() }
        )
    ]

    static func skirmish(_ config: SkirmishConfig) -> ScenarioInfo {
        let cls = ShipCatalog.byID(config.playerClassID)
        let foes = config.opposition.label
        let size = "\(config.enemyCount) \(config.enemyWeightLabel.lowercased())"
        let plural = config.enemyCount == 1 ? "ship" : "ships"
        var friends = ""
        if config.allies == 1 {
            friends = " and one ally"
        } else if config.allies > 1 {
            friends = " and \(config.allies) allies"
        }
        return ScenarioInfo(
            id: "skirmish", title: "Skirmish", subtitle: "\(foes) · \(config.environment.label)",
            briefing: "A custom engagement: \(size) \(foes) \(plural) against your \(cls.displayName)\(friends).",
            objectives: ["Destroy or drive off every enemy ship"],
            forces: "\(config.playerName) — \(cls.displayName)",
            tip: "Every skirmish is generated from its seed (\(config.seed)).",
            makeScript: { SkirmishScript(config: config) }
        )
    }
}

// MARK: - 1. Shakedown

final class ShakedownScript: ScenarioScriptBase {
    var phase = 0
    var phaseTime = 0.0

    override func setup(_ sim: Simulation) {
        sim.spawnPlayer(ShipCatalog.sentinel, name: "MCS Lodestar", at: Vec2(0, 0), heading: 0)
        let spots = [Vec2(900, -320), Vec2(1150, 260), Vec2(1500, -40)]
        for (i, p) in spots.enumerated() {
            let d = sim.spawn(ShipCatalog.drone, name: "Target Drone \(i + 1)", team: .hostile, at: p,
                              heading: sim.dice.angle(), doctrine: .drone)
            d.ai.homePosition = p
            d.throttle = 0.4
        }
        sim.addAsteroidField(center: Vec2(700, 1500), radius: 500, count: 16)
        sim.logMessage(.command, "Halvard Range is clear. Gunnery calibration may begin.", .info)
        sim.logMessage(.tactical, "Tip: click a drone or press T to target it. Beams fire on their own when it's inside an arc — G switches them to manual.", .info)
        sim.logMessage(.tactical, "Tip: Space fires a torpedo from the bow tubes; Shift-Space fires a spread.", .info)
    }

    override func update(_ sim: Simulation, dt: Double) {
        super.update(sim, dt: dt)
        phaseTime += dt
        switch phase {
        case 0:
            let drones = sim.ships.filter { $0.cls.id == "drone" && $0.isActive }
            sim.objectiveLine = "Destroy the target drones — \(3 - drones.count) of 3"
            if drones.isEmpty {
                phase = 1
                phaseTime = 0
                sim.logMessage(.command, "Calibration complete. Fine shooting, Captain.", .good)
            }
        case 1:
            sim.objectiveLine = "Calibration complete"
            if phaseTime > 4 {
                phase = 2
                phaseTime = 0
                let origin = sim.player?.position ?? .zero
                let pos = origin + Vec2(1700, 950)
                let c = spawnHostile(sim, ShipCatalog.cutter, "Bad Penny", at: pos, facing: origin, doctrine: .kite, arrive: true)
                sim.sound(.redAlert)
                sim.say(c, "Well, well. A Compact cruiser all alone on a practice range. Hand over your torpedo stocks and nobody gets hurt.")
                sim.logMessage(.tactical, "Tip: corsairs often surrender once they're badly damaged — hail them with H.", .info)
            }
        default:
            sim.objectiveLine = sim.activeHostiles().isEmpty ? "Range secure" : "Deal with the intruder"
        }
    }

    override func evaluate(_ sim: Simulation) -> Outcome? {
        if phase == 2 && sim.activeHostiles().isEmpty {
            return victory("The range is secure, and the yard crews were right about the arrays.")
        }
        return nil
    }
}

// MARK: - 2. Border Incident

final class BorderIncidentScript: ScenarioScriptBase {
    override func setup(_ sim: Simulation) {
        let start = Vec2(0, 0)
        sim.spawnPlayer(ShipCatalog.sentinel, name: "MCS Lodestar", at: start, heading: 0)
        sim.addAsteroidField(center: Vec2(1400, 0), radius: 560, count: 26, clearOf: [start])
        sim.addAsteroidField(center: Vec2(600, -1700), radius: 400, count: 12)
        let a = spawnHostile(sim, ShipCatalog.jackal, "KHS Bloodfang", at: Vec2(2800, -520), facing: start, doctrine: .joust)
        spawnHostile(sim, ShipCatalog.jackal, "KHS Rendclaw", at: Vec2(2900, 480), facing: start, doctrine: .joust)
        sim.logMessage(.comms, "Incoming transmission from the Kharsk raiders.", .info)
        sim.say(a, "Compact ship. These rocks are Hegemony hunting grounds. Leave, or be hunted.")
        sim.logMessage(.tactical, "Tip: Kharsk raiders are armoured at the prow. Their aft shields are thin — catch them as they break away.", .info)
    }

    override func update(_ sim: Simulation, dt: Double) {
        super.update(sim, dt: dt)
        let n = sim.activeHostiles().count
        sim.objectiveLine = n > 0 ? "Drive off the Kharsk raiders — \(n) remaining" : "Shoals secure"
    }

    override func evaluate(_ sim: Simulation) -> Outcome? {
        sim.activeHostiles().isEmpty ? victory("The raiders are gone and the Tessaly Shoals are open to the haulers again.") : nil
    }
}

// MARK: - 3. Convoy Run

final class ConvoyScript: ScenarioScriptBase {
    var freighterIDs: [ShipID] = []
    var saved = 0
    var lost = 0
    var wave = 0
    let beacon = Vec2(5000, 0)

    override func setup(_ sim: Simulation) {
        sim.spawnPlayer(ShipCatalog.sentinel, name: "MCS Lodestar", at: Vec2(-180, 280), heading: 0)
        let spots = [Vec2(-400, -170), Vec2(-540, 0), Vec2(-400, 170)]
        for (i, p) in spots.enumerated() {
            let f = sim.spawn(ShipCatalog.freighter, name: ShipNames.freighter[i], team: .allied, at: p, heading: 0, doctrine: .freighter)
            f.ai.waypoints = [beacon + Vec2(0, p.y * 0.5)]
            f.throttle = 1
            freighterIDs.append(f.id)
        }
        sim.markers.append(Marker(kind: .jumpBeacon, position: beacon, radius: 320, label: "JUMP BEACON"))
        sim.addAsteroidField(center: Vec2(2400, -1100), radius: 520, count: 18)
        sim.addNebula(center: Vec2(3300, 1500), radius: 650, hue: 2)
        sim.logMessage(.comms, "CMV Coriel Dawn: “Convoy is formed up and ready, Lodestar. We'll make for the beacon at best speed — which isn't saying much.”", .transmission)
        sim.logMessage(.tactical, "Tip: corsairs will go for the freighters. Keep between them and the convoy.", .info)
    }

    override func update(_ sim: Simulation, dt: Double) {
        super.update(sim, dt: dt)
        let target = Vec2(1200, 0)
        if wave == 0 && elapsed > 8 {
            wave = 1
            let a = spawnHostile(sim, ShipCatalog.cutter, "Gilded Rat", at: Vec2(1300, -2300), facing: target, doctrine: .kite, arrive: true)
            let b = spawnHostile(sim, ShipCatalog.cutter, "Loose Change", at: Vec2(1650, -2200), facing: target, doctrine: .kite, arrive: true)
            for s in [a, b] { s.ai.preferTargets = ["mule"] }
            sim.sound(.redAlert)
            sim.say(a, "Nice cargo. Shame about the escort. Cut your engines and nobody needs to get hurt.")
        } else if wave == 1 && elapsed > 48 {
            wave = 2
            let a = spawnHostile(sim, ShipCatalog.brigand, "Debt Collector", at: Vec2(3400, 1700), facing: Vec2(2400, 0), doctrine: .kite, arrive: true)
            let b = spawnHostile(sim, ShipCatalog.cutter, "Wandering Eye", at: Vec2(3700, 1500), facing: Vec2(2400, 0), doctrine: .kite, arrive: true)
            a.ai.preferTargets = ["mule"]
            b.ai.preferTargets = ["mule"]
        } else if wave == 2 && elapsed > 82 {
            wave = 3
            let a = spawnHostile(sim, ShipCatalog.cutter, "No Refunds", at: Vec2(4500, -1500), facing: Vec2(3500, 0), doctrine: .kite, arrive: true)
            let b = spawnHostile(sim, ShipCatalog.cutter, "Rusty Promise", at: Vec2(4800, -1300), facing: Vec2(3500, 0), doctrine: .kite, arrive: true)
            a.ai.preferTargets = ["mule"]
            b.ai.preferTargets = ["mule"]
            sim.logMessage(.science, "More corsairs ahead of the convoy, near the beacon!", .warning, speak: "More contacts ahead")
        }

        var enRoute = 0
        for id in freighterIDs {
            guard let f = sim.ship(id), f.isActive else { continue }
            if f.position.distance(to: beacon) < 340 {
                saved += 1
                sim.logMessage(.comms, "\(f.name): “We're at the beacon — jumping clear. Thank you, Lodestar!”", .transmission)
                sim.performJump(f)
            } else {
                enRoute += 1
            }
        }
        sim.objectiveLine = "Escort the convoy to the beacon — \(saved) safe, \(enRoute) en route, \(lost) lost"
    }

    override func shipDestroyed(_ sim: Simulation, _ ship: Ship) {
        if freighterIDs.contains(ship.id) {
            lost += 1
        }
    }

    override func evaluate(_ sim: Simulation) -> Outcome? {
        if lost >= 2 {
            return defeat("CONVOY LOST", "Too many freighters were destroyed. The Coriel colonies will go without.")
        }
        let enRoute = freighterIDs.compactMap { sim.ship($0) }.filter { $0.isActive }.count
        if enRoute == 0 && saved >= 2 {
            return victory(saved == 3 ? "All three freighters made the jump. Not a crate lost." : "Two of three freighters made it through. The colonies will have what they need.")
        }
        return nil
    }

    override func playerJumped(_ sim: Simulation) -> Outcome {
        Outcome(kind: .withdrawal, title: "CONVOY ABANDONED", detail: "You jumped out and left the freighters to fend for themselves.")
    }
}

// MARK: - 4. Shadows in the Shoal

final class ShoalScript: ScenarioScriptBase {
    var firstContact = false

    override func setup(_ sim: Simulation) {
        let start = Vec2(-1600, -300)
        sim.spawnPlayer(ShipCatalog.sentinel, name: "MCS Lodestar", at: start, heading: 0)
        sim.addNebula(center: Vec2(900, 0), radius: 1250, hue: 1)
        sim.addNebula(center: Vec2(-500, 1600), radius: 650, hue: 0)
        sim.addAsteroidField(center: Vec2(1500, -1500), radius: 450, count: 14)
        let a = spawnHostile(sim, ShipCatalog.shade, "Quiet Hour", at: Vec2(1300, -700), facing: start, doctrine: .ambush)
        let b = spawnHostile(sim, ShipCatalog.specter, "Pale Verdict", at: Vec2(2000, 700), facing: start, doctrine: .ambush)
        for s in [a, b] {
            s.shroud = .on
            s.throttle = 0.6
        }
        sim.logMessage(.science, "Captain, I'm reading sensor ghosts ahead — there one moment and gone the next.", .info)
        sim.logMessage(.science, "Tip: a sensor sweep (B) reveals shrouded ships nearby for six seconds.", .info)
    }

    override func update(_ sim: Simulation, dt: Double) {
        super.update(sim, dt: dt)
        let n = sim.activeHostiles().count
        if !firstContact && sim.enemiesInContact {
            firstContact = true
            sim.sound(.redAlert)
        }
        sim.objectiveLine = n > 0 ? "Hunt down the Veyl stalkers — \(n) remaining" : "Nebula clear"
    }

    override func evaluate(_ sim: Simulation) -> Outcome? {
        sim.activeHostiles().isEmpty ? victory("The stalkers are gone. Survey traffic can return to the Ishara Nebula.") : nil
    }
}

// MARK: - 5. Last Light

final class LastLightScript: ScenarioScriptBase {
    var outpostID: ShipID = -1
    var wave = 0
    var reliefArrived = false
    var routed = false
    let reliefTime = 195.0

    override func setup(_ sim: Simulation) {
        let outpost = sim.spawn(ShipCatalog.outpost, name: "Outpost Vigil", team: .allied, at: Vec2(600, 0), heading: 0, doctrine: .station)
        outpostID = outpost.id
        sim.spawnPlayer(ShipCatalog.sentinel, name: "MCS Lodestar", at: Vec2(150, 420), heading: 0)
        let ally = sim.spawn(ShipCatalog.kite, name: "MCS Halcyon", team: .allied, at: Vec2(950, -380), heading: 0, doctrine: .escort)
        ally.ai.guardID = outpost.id
        sim.addAsteroidField(center: Vec2(-1700, -1300), radius: 600, count: 20)
        sim.logMessage(.comms, "Outpost Vigil: “Lodestar, Halcyon — glad to see you. Long-range sensors show Kharsk ships closing from three directions.”", .transmission)
        sim.logMessage(.tactical, "Tip: raiders making runs on the outpost turn their sterns to you.", .info)
    }

    override func update(_ sim: Simulation, dt: Double) {
        super.update(sim, dt: dt)
        let vigil = Vec2(600, 0)
        if wave == 0 && elapsed > 6 {
            wave = 1
            let a = spawnHostile(sim, ShipCatalog.jackal, "KHS Gorehound", at: Vec2(3400, -900), facing: vigil, doctrine: .joust, arrive: true)
            spawnHostile(sim, ShipCatalog.jackal, "KHS Ashmaw", at: Vec2(3600, -600), facing: vigil, doctrine: .joust, arrive: true)
            a.ai.preferTargets = ["outpost"]
            sim.sound(.redAlert)
            sim.say(a, "Your little lantern goes dark tonight, Compact.")
        } else if wave == 1 && elapsed > 60 {
            wave = 2
            let a = spawnHostile(sim, ShipCatalog.maul, "KHS Ironjaw", at: Vec2(-2700, 1700), facing: vigil, doctrine: .joust, arrive: true)
            let b = spawnHostile(sim, ShipCatalog.jackal, "KHS Blackthorn", at: Vec2(-2900, 1400), facing: vigil, doctrine: .joust, arrive: true)
            b.ai.preferTargets = ["outpost"]
            sim.say(a, "Burn the station. Kill anyone who tries to stop you.")
        } else if wave == 2 && elapsed > 122 {
            wave = 3
            let a = spawnHostile(sim, ShipCatalog.maul, "KHS Harrowgrim", at: Vec2(2900, 2300), facing: vigil, doctrine: .joust, arrive: true)
            spawnHostile(sim, ShipCatalog.jackal, "KHS Rendclaw", at: Vec2(3200, 2100), facing: vigil, doctrine: .joust, arrive: true)
            let c = spawnHostile(sim, ShipCatalog.jackal, "KHS Emberfist", at: Vec2(2700, 2600), facing: vigil, doctrine: .joust, arrive: true)
            a.ai.preferTargets = ["outpost"]
            c.ai.preferTargets = ["outpost"]
            sim.logMessage(.science, "Third wave inbound — a destroyer and two raiders!", .warning, speak: "Third wave inbound")
        }

        if !reliefArrived && elapsed > reliefTime {
            reliefArrived = true
            let b = sim.spawn(ShipCatalog.bastion, name: "MCS Bulwark", team: .allied, at: Vec2(-500, -600), heading: 0, doctrine: .line)
            let c = sim.spawn(ShipCatalog.sentinel, name: "MCS Clarion", team: .allied, at: Vec2(-650, -350), heading: 0, doctrine: .line)
            sim.arrive(b)
            sim.arrive(c)
            sim.logMessage(.comms, "MCS Bulwark: “Relief fleet on station. Vigil, Lodestar — we'll take it from here.”", .transmission, speak: "Relief fleet has arrived")
        }
        if reliefArrived && !routed && elapsed > reliefTime + 6 {
            routed = true
            for s in sim.activeHostiles() where s.cls.hasJumpDrive {
                sim.beginRetreat(s)
            }
            sim.logMessage(.tactical, "The Kharsk are breaking off!", .good)
        }

        let vigilShip = sim.ship(outpostID)
        let pct = Int(((vigilShip?.hullFraction ?? 0) * 100).rounded())
        if reliefArrived {
            sim.objectiveLine = "Relief fleet on station — Vigil hull \(pct)%"
        } else {
            let left = max(0, Int(reliefTime - elapsed))
            sim.objectiveLine = "Hold until the relief fleet arrives — \(left / 60):\(pad2(left % 60)) · Vigil hull \(pct)%"
        }
    }

    func pad2(_ n: Int) -> String {
        n < 10 ? "0\(n)" : "\(n)"
    }

    override func evaluate(_ sim: Simulation) -> Outcome? {
        guard let vigil = sim.ship(outpostID) else { return nil }
        if !vigil.alive {
            return defeat("OUTPOST LOST", "Outpost Vigil has fallen. The Harrow frontier is blind.")
        }
        if reliefArrived && (elapsed > reliefTime + 14 || sim.activeHostiles().isEmpty) {
            return victory("Vigil held. When the relief fleet dropped out of jump, the war-clans broke and ran.")
        }
        if wave >= 3 && sim.activeHostiles().isEmpty {
            return victory("You broke the war-clans before the relief fleet even arrived. Vigil's lights stay on.")
        }
        return nil
    }

    override func playerJumped(_ sim: Simulation) -> Outcome {
        Outcome(kind: .withdrawal, title: "VIGIL ABANDONED", detail: "You jumped out and left Outpost Vigil to the war-clans.")
    }
}

// MARK: - 6. Calder's Reach

final class FleetActionScript: ScenarioScriptBase {
    override func setup(_ sim: Simulation) {
        let start = Vec2(0, 0)
        sim.spawnPlayer(ShipCatalog.bastion, name: "MCS Ardent", at: start, heading: 0)
        sim.spawn(ShipCatalog.sentinel, name: "MCS Clarion", team: .allied, at: Vec2(-180, -300), heading: 0, doctrine: .line)
        sim.spawn(ShipCatalog.kite, name: "MCS Halcyon", team: .allied, at: Vec2(-180, 300), heading: 0, doctrine: .line)
        sim.addAsteroidField(center: Vec2(1900, -1400), radius: 600, count: 22)
        sim.addNebula(center: Vec2(2700, 1100), radius: 820, hue: 1)
        let lead = spawnHostile(sim, ShipCatalog.maul, "KHS Ironjaw", at: Vec2(3100, -200), facing: start, doctrine: .joust)
        spawnHostile(sim, ShipCatalog.jackal, "KHS Ashmaw", at: Vec2(3300, -650), facing: start, doctrine: .joust)
        spawnHostile(sim, ShipCatalog.jackal, "KHS Harrowgrim", at: Vec2(3300, 300), facing: start, doctrine: .joust)
        let veyl = spawnHostile(sim, ShipCatalog.specter, "Last Courtesy", at: Vec2(2700, 1100), facing: start, doctrine: .ambush)
        veyl.shroud = .on
        sim.logMessage(.comms, "Incoming transmission from the Kharsk flagship.", .info)
        sim.say(lead, "Three Compact ships. The clans will sing about this day — about how quickly you died.")
        sim.logMessage(.science, "Three Kharsk contacts. And something else in the nebula, Captain — I can't get a lock.", .warning)
    }

    override func update(_ sim: Simulation, dt: Double) {
        super.update(sim, dt: dt)
        let n = sim.activeHostiles().count
        sim.objectiveLine = n > 0 ? "Defeat the enemy force — \(n) remaining" : "Calder's Reach secure"
    }

    override func evaluate(_ sim: Simulation) -> Outcome? {
        sim.activeHostiles().isEmpty ? victory("Calder's Reach is ours. Whatever the Kharsk and the Veyl were planning, it ends here.") : nil
    }
}

// MARK: - 7. The Iron Tyrant

final class IronTyrantScript: ScenarioScriptBase {
    var tyrantID: ShipID = -1

    override func setup(_ sim: Simulation) {
        let start = Vec2(0, 0)
        sim.spawnPlayer(ShipCatalog.sentinel, name: "MCS Lodestar", at: start, heading: 0)
        sim.spawn(ShipCatalog.kite, name: "MCS Halcyon", team: .allied, at: Vec2(-140, 260), heading: 0, doctrine: .line)
        sim.addAsteroidField(center: Vec2(1700, -1200), radius: 520, count: 18)
        sim.addAsteroidField(center: Vec2(1800, 1250), radius: 520, count: 18)
        let t = spawnHostile(sim, ShipCatalog.tyrant, "KHS Gravemaker", at: Vec2(3300, 0), facing: start, doctrine: .joust)
        tyrantID = t.id
        spawnHostile(sim, ShipCatalog.jackal, "KHS Gorehound", at: Vec2(3050, -550), facing: start, doctrine: .joust)
        spawnHostile(sim, ShipCatalog.jackal, "KHS Emberfist", at: Vec2(3050, 550), facing: start, doctrine: .joust)
        sim.logMessage(.comms, "Incoming transmission from the Gravemaker.", .info)
        sim.say(t, "I am Ushkar, Warlord of the Iron Clans. Three worlds burned for me. Yours will light the fourth pyre.")
        sim.logMessage(.tactical, "Tip: the Gravemaker's guns all face forward. Stay off her bow.", .info)
    }

    override func update(_ sim: Simulation, dt: Double) {
        super.update(sim, dt: dt)
        if let t = sim.ship(tyrantID), t.isActive {
            sim.objectiveLine = "Destroy the Gravemaker — hull \(Int((t.hullFraction * 100).rounded()))%"
        } else {
            sim.objectiveLine = "The Gravemaker is finished"
        }
    }

    override func evaluate(_ sim: Simulation) -> Outcome? {
        guard let t = sim.ship(tyrantID) else { return nil }
        if !t.isCombatant {
            return victory("The Gravemaker is finished. The Iron Clans will remember the name Lodestar.")
        }
        return nil
    }
}

// MARK: - Skirmish

struct SkirmishConfig {
    enum Environment: Int, CaseIterable {
        case openSpace, asteroids, nebula, both

        var label: String { ["Open Space", "Asteroid Field", "Nebula", "Asteroids & Nebula"][rawValue] }
    }

    enum Opposition: Int, CaseIterable {
        case kharsk, veyl, corsairs, mixed

        var label: String { ["Kharsk", "Veyl", "Corsair", "Mixed"][rawValue] }
    }

    var playerClassID = "sentinel"
    var playerName = "MCS Lodestar"
    var opposition: Opposition = .kharsk
    var enemyCount = 2
    var enemyWeight = 1          // 0 light, 1 standard, 2 heavy
    var allies = 0
    var environment: Environment = .asteroids
    var seed: UInt64 = 1

    var enemyWeightLabel: String { ["Light", "Standard", "Heavy"][max(0, min(2, enemyWeight))] }
}

final class SkirmishScript: ScenarioScriptBase {
    let config: SkirmishConfig

    init(config: SkirmishConfig) {
        self.config = config
        super.init()
    }

    func pool(_ faction: Faction, weight: Int) -> [ShipClass] {
        switch faction {
        case .kharsk:
            return [[ShipCatalog.jackal], [ShipCatalog.jackal, ShipCatalog.maul], [ShipCatalog.maul, ShipCatalog.tyrant]][weight]
        case .veyl:
            return [[ShipCatalog.shade], [ShipCatalog.shade, ShipCatalog.specter], [ShipCatalog.specter]][weight]
        default:
            return [[ShipCatalog.cutter], [ShipCatalog.cutter, ShipCatalog.brigand], [ShipCatalog.brigand]][weight]
        }
    }

    override func setup(_ sim: Simulation) {
        let start = Vec2(0, 0)
        let cls = ShipCatalog.byID(config.playerClassID)
        let name = config.playerName.trimmingCharacters(in: .whitespaces).isEmpty ? "MCS Lodestar" : config.playerName
        sim.spawnPlayer(cls, name: name, at: start, heading: 0)

        let allyClasses = [ShipCatalog.kite, ShipCatalog.sentinel]
        var usedNames = Set<String>([name])
        for i in 0..<max(0, min(3, config.allies)) {
            let ac = allyClasses[i % 2]
            let an = uniqueName(sim, .compact, &usedNames)
            let y = (i % 2 == 0 ? -1.0 : 1.0) * Double(260 + 120 * (i / 2))
            sim.spawn(ac, name: an, team: .allied, at: Vec2(-160 - Double(i) * 40, y), heading: 0, doctrine: .line)
        }

        switch config.environment {
        case .openSpace:
            break
        case .asteroids:
            sim.addAsteroidField(center: Vec2(1500, 0), radius: 650, count: 28, clearOf: [start])
            sim.addAsteroidField(center: Vec2(400, -1800), radius: 450, count: 12)
        case .nebula:
            sim.addNebula(center: Vec2(1700, 600), radius: 900, hue: sim.dice.int(3))
        case .both:
            sim.addAsteroidField(center: Vec2(1300, -900), radius: 550, count: 20, clearOf: [start])
            sim.addNebula(center: Vec2(1900, 900), radius: 800, hue: sim.dice.int(3))
        }

        let factions: [Faction]
        switch config.opposition {
        case .kharsk: factions = [.kharsk]
        case .veyl: factions = [.veyl]
        case .corsairs: factions = [.corsair]
        case .mixed: factions = [.kharsk, .veyl, .corsair]
        }
        let count = max(1, min(6, config.enemyCount))
        let weight = max(0, min(2, config.enemyWeight))
        for i in 0..<count {
            let faction = factions[i % factions.count]
            let options = pool(faction, weight: weight)
            let ecls = (weight == 2 && i == 0) ? options[options.count - 1] : sim.dice.pick(options)
            let lateral = (Double(i) - Double(count - 1) / 2) * 520
            let pos = Vec2(3000 + sim.dice.range(-200, 200), lateral + sim.dice.range(-120, 120))
            let en = uniqueName(sim, faction, &usedNames)
            let s = spawnHostile(sim, ecls, en, at: pos, facing: start, doctrine: doctrine(for: faction))
            if faction == .veyl && sim.dice.chance(0.6) {
                s.shroud = .on
            }
        }
        sim.logMessage(.command, "Skirmish begins. Seed \(config.seed).", .info)
    }

    func uniqueName(_ sim: Simulation, _ faction: Faction, _ used: inout Set<String>) -> String {
        let pool = ShipNames.pool(for: faction)
        for _ in 0..<20 {
            let n = sim.dice.pick(pool)
            if !used.contains(n) {
                used.insert(n)
                return n
            }
        }
        let n = "\(sim.dice.pick(pool)) \(used.count + 1)"
        used.insert(n)
        return n
    }

    override func update(_ sim: Simulation, dt: Double) {
        super.update(sim, dt: dt)
        let n = sim.activeHostiles().count
        sim.objectiveLine = n > 0 ? "Defeat the enemy — \(n) remaining" : "Battle won"
    }

    override func evaluate(_ sim: Simulation) -> Outcome? {
        sim.activeHostiles().isEmpty ? victory("The enemy has been destroyed, captured or driven off.") : nil
    }
}
