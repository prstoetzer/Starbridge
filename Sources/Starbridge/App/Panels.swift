// Panels.swift — the bridge stations: helm, engineering, shields, science,
// tactical, contacts, damage control and the bridge log.

import SwiftUI

// MARK: - Helm

struct HelmPanel: View {
    @EnvironmentObject var game: GameController

    var body: some View {
        Panel(title: "HELM", code: "STN 01") {
            if let s = game.sim.player {
                HelmContent(ship: s)
            }
        }
    }
}

struct HelmContent: View {
    @EnvironmentObject var game: GameController
    let ship: Ship

    var modeText: String {
        switch ship.helmMode {
        case .manual: return "MANUAL"
        case .pursue: return "PURSUIT"
        case .orbit: return ship.orbitDirection > 0 ? "ORBIT STBD" : "ORBIT PORT"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .top, spacing: 10) {
                CompassView(heading: ship.heading, desired: ship.desiredHeading)
                    .frame(width: 86, height: 86)
                VStack(alignment: .leading, spacing: 4) {
                    Readout("HDG", pad3(compassBearing(ship.heading)))
                    Readout("SPD", "\(Int(ship.speed)) / \(Int(ship.effectiveMaxSpeed))")
                    Readout("THR", percent(ship.throttle))
                    Readout("MODE", modeText, color: ship.helmMode == .manual ? Theme.text : Theme.amber)
                    Readout("EVAS", ship.evasive ? "ACTIVE" : "OFF", color: ship.evasive ? Theme.amber : Theme.dim)
                }
            }
            Slider(value: Binding(get: { ship.throttle }, set: { game.perform(.setThrottle($0)) }), in: 0...1)
                .controlSize(.small)
                .tint(Theme.accent)
            HStack(spacing: 4) {
                Button("STOP") { game.press(.allStop) }
                Button("½") { game.press(.setThrottle(0.5)) }
                Button("FULL") { game.press(.fullAhead) }
            }
            .buttonStyle(ConsoleButtonStyle(compact: true))
            HStack(spacing: 4) {
                Button("PURSUE") { game.press(.pursue) }
                    .buttonStyle(ConsoleButtonStyle(active: ship.helmMode == .pursue, compact: true))
                Button("ORBIT") { game.press(.orbit) }
                    .buttonStyle(ConsoleButtonStyle(active: ship.helmMode == .orbit, compact: true))
                Button("EVASIVE") { game.press(.toggleEvasive) }
                    .buttonStyle(ConsoleButtonStyle(color: Theme.amber, active: ship.evasive, compact: true))
            }
            JumpControl(ship: ship)
        }
    }
}

struct CompassView: View {
    let heading: Double
    let desired: Double

    var body: some View {
        Canvas { ctx, size in
            let cx = Double(size.width) / 2
            let cy = Double(size.height) / 2
            let r = min(cx, cy) - 2
            let ring = Path(ellipseIn: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))
            ctx.fill(ring, with: .color(Theme.panelHi))
            ctx.stroke(ring, with: .color(Theme.border), lineWidth: 1)
            var ticks = Path()
            for i in 0..<36 {
                let a = Double(i) * .pi / 18 - .pi / 2
                let inner = i % 3 == 0 ? r - 7 : r - 3.5
                ticks.move(to: CGPoint(x: cx + cos(a) * inner, y: cy + sin(a) * inner))
                ticks.addLine(to: CGPoint(x: cx + cos(a) * r, y: cy + sin(a) * r))
            }
            ctx.stroke(ticks, with: .color(Theme.dim.opacity(0.7)), lineWidth: 1)
            for (i, label) in ["000", "090", "180", "270"].enumerated() {
                let a = Double(i) * .pi / 2 - .pi / 2
                let p = CGPoint(x: cx + cos(a) * (r - 16), y: cy + sin(a) * (r - 16))
                ctx.draw(Text(label).font(Theme.mono(7.5)).foregroundColor(Theme.faint), at: p, anchor: .center)
            }
            // desired heading marker
            let da = desired
            var marker = Path()
            marker.move(to: CGPoint(x: cx + cos(da) * (r - 1), y: cy + sin(da) * (r - 1)))
            marker.addLine(to: CGPoint(x: cx + cos(da + 0.12) * (r + 5), y: cy + sin(da + 0.12) * (r + 5)))
            marker.addLine(to: CGPoint(x: cx + cos(da - 0.12) * (r + 5), y: cy + sin(da - 0.12) * (r + 5)))
            marker.closeSubpath()
            ctx.fill(marker, with: .color(Theme.amber))
            // heading needle
            var needle = Path()
            needle.move(to: CGPoint(x: cx - cos(heading) * 8, y: cy - sin(heading) * 8))
            needle.addLine(to: CGPoint(x: cx + cos(heading) * (r - 9), y: cy + sin(heading) * (r - 9)))
            ctx.stroke(needle, with: .color(Theme.accent), lineWidth: 2)
            ctx.fill(Path(ellipseIn: CGRect(x: cx - 3, y: cy - 3, width: 6, height: 6)), with: .color(Theme.accent))
        }
    }
}

struct JumpControl: View {
    @EnvironmentObject var game: GameController
    let ship: Ship

    var label: String {
        if ship.health(.jumpDrive) < 0.5 { return "DAMAGED" }
        if ship.jumpCharge >= 1 { return "JUMP NOW" }
        if ship.jumpCharging { return "CANCEL" }
        return "CHARGE"
    }

    var body: some View {
        HStack(spacing: 6) {
            Text("JUMP")
                .font(Theme.mono(9, .semibold))
                .foregroundColor(Theme.dim)
                .frame(width: 34, alignment: .leading)
            SegmentBar(fraction: ship.jumpCharge, color: ship.jumpCharge >= 1 ? Theme.good : Theme.amber, segments: 14)
            Button(label) {
                game.press(.jump)
            }
            .buttonStyle(ConsoleButtonStyle(color: ship.jumpCharge >= 1 ? Theme.good : Theme.amber,
                                            active: ship.jumpCharge >= 1, compact: true))
            .frame(width: 76)
        }
        .help("Charge the jump drive (J), then press again to leave the battle.")
    }
}

// MARK: - Engineering

struct EngineeringPanel: View {
    @EnvironmentObject var game: GameController

    var body: some View {
        Panel(title: "ENGINEERING", code: "STN 02", accent: Theme.amber) {
            if let s = game.sim.player {
                EngineeringContent(ship: s)
            }
        }
    }
}

struct EngineeringContent: View {
    @EnvironmentObject var game: GameController
    let ship: Ship

    var heatColor: Color {
        if ship.heat > 0.75 { return Theme.danger }
        if ship.heat > 0.45 { return Theme.warn }
        return Theme.amber
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Readout("CORE", ship.coreEjected ? "EJECTED" : percent(ship.health(.reactor)),
                        color: ship.coreEjected ? Theme.danger : Theme.fractionColor(ship.health(.reactor)))
                Spacer()
                Text("POWER \(ship.allocatedPips)/\(ship.availablePips)")
                    .font(Theme.mono(10, .semibold))
                    .foregroundColor(ship.allocatedPips < ship.availablePips ? Theme.amber : Theme.text)
            }
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(PowerChannel.allCases, id: \.rawValue) { ch in
                    PipColumn(ship: ship, channel: ch)
                }
            }
            HStack(spacing: 4) {
                ForEach(PowerPreset.allCases, id: \.label) { preset in
                    Button(preset.label) {
                        game.press(.preset(preset))
                    }
                }
            }
            .buttonStyle(ConsoleButtonStyle(color: Theme.amber, compact: true))
            HStack(spacing: 6) {
                Text("HEAT")
                    .font(Theme.mono(9, .semibold))
                    .foregroundColor(Theme.dim)
                    .frame(width: 34, alignment: .leading)
                SegmentBar(fraction: ship.heat, color: heatColor, segments: 14)
                Button(ship.overload ? "OVERLOAD ●" : "OVERLOAD") {
                    game.press(.toggleOverload)
                }
                .buttonStyle(ConsoleButtonStyle(color: ship.overloadLockout ? Theme.faint : Theme.danger,
                                                active: ship.overload, compact: true))
                .frame(width: 86)
            }
            .help("Overload boosts every system by 25% but heats the reactor. At 100% heat it trips and damages the core.")
        }
    }
}

struct PipColumn: View {
    @EnvironmentObject var game: GameController
    let ship: Ship
    let channel: PowerChannel

    var factor: Double {
        switch channel {
        case .engines: return ship.engineSpeedFactor
        case .weapons: return ship.weaponsFactor
        case .shields: return ship.shieldsFactor
        case .systems: return ship.systemsFactor
        }
    }

    var helpText: String {
        switch channel {
        case .engines: return "Engines: top speed, acceleration and turn rate."
        case .weapons: return "Weapons: how fast beams recharge and torpedo tubes reload."
        case .shields: return "Shields: how fast shield facings regenerate."
        case .systems: return "Systems: sensors, scan speed, accuracy, repair speed and the jump drive."
        }
    }

    func pipColor(_ i: Int) -> Color {
        if i > 6 { return Theme.danger }
        if i > 4 { return Theme.warn }
        return Theme.amber
    }

    var body: some View {
        let level = ship.pips[channel.rawValue]
        VStack(spacing: 2) {
            ForEach(Array((1...8).reversed()), id: \.self) { i in
                Rectangle()
                    .fill(i <= level ? pipColor(i) : Theme.faint.opacity(0.25))
                    .frame(height: 6)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        game.press(.setPips(channel, i == level ? i - 1 : i))
                    }
            }
            Text(channel.label)
                .font(Theme.mono(9, .bold))
                .foregroundColor(Theme.text)
                .padding(.top, 2)
            Text("×" + String(format: "%.2f", factor))
                .font(Theme.mono(8))
                .foregroundColor(Theme.dim)
            HStack(spacing: 2) {
                Button("−") { game.press(.setPips(channel, level - 1)) }
                Button("+") { game.press(.setPips(channel, level + 1)) }
            }
            .buttonStyle(ConsoleButtonStyle(color: Theme.amber, compact: true))
        }
        .frame(maxWidth: .infinity)
        .help(helpText)
    }
}

// MARK: - Shields

struct ShieldsPanel: View {
    @EnvironmentObject var game: GameController

    var body: some View {
        Panel(title: "SHIELDS", code: "STN 03") {
            if let s = game.sim.player {
                ShieldsContent(ship: s)
            }
        }
    }
}

struct ShieldsContent: View {
    @EnvironmentObject var game: GameController
    let ship: Ship

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .center, spacing: 10) {
                ShieldDiagram(ship: ship, pointUp: true)
                    .frame(width: 104, height: 104)
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Facing.allCases, id: \.rawValue) { f in
                        ShieldRow(ship: ship, facing: f)
                    }
                    Readout("GEN", percent(ship.health(.shieldGenerator)),
                            color: Theme.fractionColor(ship.health(.shieldGenerator)), labelWidth: 34)
                }
            }
            HStack(spacing: 3) {
                Button("FWD") { game.press(.reinforce(.fore)) }
                    .buttonStyle(ConsoleButtonStyle(active: ship.reinforced == .fore, compact: true))
                Button("PORT") { game.press(.reinforce(.port)) }
                    .buttonStyle(ConsoleButtonStyle(active: ship.reinforced == .port, compact: true))
                Button("STBD") { game.press(.reinforce(.starboard)) }
                    .buttonStyle(ConsoleButtonStyle(active: ship.reinforced == .starboard, compact: true))
                Button("AFT") { game.press(.reinforce(.aft)) }
                    .buttonStyle(ConsoleButtonStyle(active: ship.reinforced == .aft, compact: true))
                Button("BAL") { game.press(.reinforce(nil)) }
                    .buttonStyle(ConsoleButtonStyle(active: ship.reinforced == nil, compact: true))
            }
            .help("Reinforcing a facing raises its capacity by 25% and speeds its recharge, at the expense of the others.")
        }
    }
}

struct ShieldRow: View {
    let ship: Ship
    let facing: Facing

    var body: some View {
        let frac = min(1, ship.shieldFraction(facing))
        HStack(spacing: 5) {
            Text(facing.short)
                .font(Theme.mono(9, .semibold))
                .foregroundColor(ship.reinforced == facing ? Theme.accent : Theme.dim)
                .frame(width: 34, alignment: .leading)
            SegmentBar(fraction: ship.shieldsActive ? frac : 0, color: Theme.fractionColor(frac), segments: 10, height: 6)
                .frame(width: 60)
            Text("\(Int(ship.shields[facing.rawValue]))")
                .font(Theme.mono(9.5))
                .foregroundColor(Theme.text)
                .frame(width: 28, alignment: .trailing)
        }
    }
}

/// A ship silhouette with its four shield facings.
struct ShieldDiagram: View {
    let ship: Ship
    var pointUp: Bool = true
    var exposed: Facing? = nil

    var body: some View {
        Canvas { ctx, size in
            let cx = Double(size.width) / 2
            let cy = Double(size.height) / 2
            let R = min(cx, cy) - 6
            let rot = pointUp ? -Double.pi / 2 : 0
            var g = ctx
            g.translateBy(x: CGFloat(cx), y: CGFloat(cy))
            g.rotate(by: .radians(rot))
            let L = R * 1.05
            var hull = g
            hull.scaleBy(x: CGFloat(L), y: CGFloat(L))
            let pal = ShipArt.palette(for: ship)
            hull.fill(ShipArt.hull(ship.cls.style), with: .color(pal.fillLight.opacity(0.7)))
            hull.stroke(ShipArt.hull(ship.cls.style), with: .color(pal.line.opacity(0.8)), lineWidth: CGFloat(1.0 / L))
            for f in Facing.allCases {
                let frac = ship.shieldsActive ? min(1, ship.shieldFraction(f)) : 0
                var arc = Path()
                let a0 = f.centerAngle - deg(40)
                let a1 = f.centerAngle + deg(40)
                for i in 0...16 {
                    let a = a0 + (a1 - a0) * Double(i) / 16
                    let p = CGPoint(x: cos(a) * R, y: sin(a) * R)
                    if i == 0 { arc.move(to: p) } else { arc.addLine(to: p) }
                }
                g.stroke(arc, with: .color(Theme.faint.opacity(0.35)), lineWidth: 5)
                if frac > 0 {
                    let w = 2 + 4 * frac + (ship.reinforced == f ? 2 : 0)
                    g.stroke(arc, with: .color(Theme.fractionColor(frac)), lineWidth: CGFloat(w))
                }
                if exposed == f {
                    g.stroke(arc, with: .color(Color.white.opacity(0.8)), lineWidth: 1)
                }
                let flash = ship.shieldFlash[f.rawValue]
                if flash > 0.02 {
                    g.stroke(arc, with: .color(Color.white.opacity(0.6 * flash)), lineWidth: CGFloat(7 * flash))
                }
            }
        }
    }
}

// MARK: - Science / target

struct TargetPanel: View {
    @EnvironmentObject var game: GameController

    var body: some View {
        Panel(title: "SCIENCE · TARGET", code: "STN 04", accent: Theme.violet) {
            if let p = game.sim.player, let t = game.sim.ship(p.targetID), t.isActive {
                TargetDetails(player: p, target: t)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    Text("No target. Click a contact on the plot, or press T for the nearest hostile.")
                        .font(Theme.mono(10))
                        .foregroundColor(Theme.dim)
                        .fixedSize(horizontal: false, vertical: true)
                    if let p = game.sim.player {
                        SensorRow(player: p)
                    }
                }
            }
        }
    }
}

struct TargetDetails: View {
    @EnvironmentObject var game: GameController
    let player: Ship
    let target: Ship

    var scanned: Bool { player.scanned.contains(target.id) }

    var hullText: String {
        if scanned { return percent(target.hullFraction) }
        let rough = (target.hullFraction * 4).rounded() / 4
        return "~" + percent(rough)
    }

    var aspectText: String {
        let f = target.facing(toward: player.position)
        return "their \(f.short) shield faces us"
    }

    var worstSystems: [Subsystem] {
        Array(target.systems.sorted { $0.health < $1.health }.prefix(6))
    }

    var body: some View {
        let dist = Int(player.position.distance(to: target.position))
        let bearing = compassBearing((target.position - player.position).angle)
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(target.name)
                    .font(Theme.mono(12, .bold))
                    .foregroundColor(target.surrendered ? Theme.dim : Theme.teamColor(target.team))
                    .lineLimit(1)
                Spacer(minLength: 4)
                TagLabel(text: target.surrendered ? "SURRENDERED" : target.cls.faction.shortName.uppercased(),
                         color: Theme.factionColor(target.cls.faction))
            }
            Text(target.cls.displayName)
                .font(Theme.mono(9.5))
                .foregroundColor(Theme.dim)
            HStack(spacing: 14) {
                Readout("RNG", "\(dist)", labelWidth: 26)
                Readout("BRG", pad3(bearing), labelWidth: 26)
                Readout("SPD", "\(Int(target.speed))", labelWidth: 26)
            }
            Text(aspectText.uppercased())
                .font(Theme.mono(9, .semibold))
                .foregroundColor(Theme.amber)
            HStack(alignment: .top, spacing: 10) {
                ShieldDiagram(ship: target, pointUp: true, exposed: target.facing(toward: player.position))
                    .frame(width: 74, height: 74)
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("HULL")
                            .font(Theme.mono(9, .semibold))
                            .foregroundColor(Theme.dim)
                        Spacer()
                        Text(hullText)
                            .font(Theme.mono(10, .bold))
                            .foregroundColor(Theme.fractionColor(target.hullFraction))
                    }
                    SegmentBar(fraction: target.hullFraction, color: Theme.fractionColor(target.hullFraction), segments: 16)
                    Readout("CREW", scanned ? "\(target.crew)" : "—", labelWidth: 34)
                    Readout("SHRD", target.cls.hasShroud ? (target.shroud == .off ? "DOWN" : "ACTIVE") : "NONE",
                            color: target.shroud == .off ? Theme.dim : Theme.violet, labelWidth: 34)
                }
            }
            if scanned {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(worstSystems.enumerated()), id: \.offset) { item in
                        TargetSystemRow(system: item.element)
                    }
                }
            } else {
                Text(player.scanTargetID == target.id ? "Scanning…" : "Not scanned — press C for system readouts and subsystem targeting.")
                    .font(Theme.mono(9))
                    .foregroundColor(Theme.violet)
                    .fixedSize(horizontal: false, vertical: true)
            }
            SensorRow(player: player)
            HStack(spacing: 4) {
                Button("HAIL") { game.press(.hail) }
                Button("PURSUE") { game.press(.pursue) }
                Button("ORBIT") { game.press(.orbit) }
            }
            .buttonStyle(ConsoleButtonStyle(compact: true))
        }
    }
}

struct TargetSystemRow: View {
    let system: Subsystem

    var body: some View {
        HStack(spacing: 5) {
            Text(system.name)
                .font(Theme.mono(9))
                .foregroundColor(system.isOffline ? Theme.danger : Theme.text)
                .lineLimit(1)
            Spacer(minLength: 2)
            SegmentBar(fraction: system.fraction, color: Theme.fractionColor(system.fraction), segments: 8, height: 5)
                .frame(width: 50)
            Text(percent(system.fraction))
                .font(Theme.mono(9))
                .foregroundColor(Theme.dim)
                .frame(width: 32, alignment: .trailing)
        }
    }
}

struct SensorRow: View {
    @EnvironmentObject var game: GameController
    let player: Ship

    var scanLabel: String {
        player.scanTargetID != nil ? "SCAN \(Int(player.scanProgress * 100))%" : "SCAN (C)"
    }

    var sweepLabel: String {
        player.sweepCooldown > 0 ? "SWEEP \(Int(player.sweepCooldown.rounded(.up)))s" : "SWEEP (B)"
    }

    var body: some View {
        HStack(spacing: 4) {
            Button(scanLabel) { game.press(.scan) }
                .buttonStyle(ConsoleButtonStyle(color: Theme.violet, active: player.scanTargetID != nil, compact: true))
            Button(sweepLabel) { game.press(.sensorSweep) }
                .buttonStyle(ConsoleButtonStyle(color: player.sweepCooldown > 0 ? Theme.faint : Theme.violet, compact: true))
                .help("A sensor sweep reveals shrouded and nebula-hidden ships nearby for six seconds.")
        }
    }
}

// MARK: - Tactical

struct WeaponsPanel: View {
    @EnvironmentObject var game: GameController

    var body: some View {
        Panel(title: "TACTICAL", code: "STN 05", accent: Theme.danger) {
            if let p = game.sim.player {
                WeaponsContent(ship: p, target: game.sim.ship(p.targetID))
            }
        }
    }
}

struct WeaponsContent: View {
    @EnvironmentObject var game: GameController
    let ship: Ship
    let target: Ship?

    let gridColumns = [GridItem(.flexible(), spacing: 3), GridItem(.flexible(), spacing: 3), GridItem(.flexible(), spacing: 3)]

    var body: some View {
        let scanned = target.map { ship.scanned.contains($0.id) } ?? false
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(ship.weapons.indices), id: \.self) { i in
                WeaponRow(ship: ship, index: i, target: target)
            }
            HStack(spacing: 4) {
                Button("BEAMS") { game.press(.fireBeams) }
                    .help("Fire every beam array that bears on the target (F).")
                Button("TORPEDO") { game.press(.fireTorpedo) }
                    .help("Fire one torpedo (Space).")
                Button("SPREAD") { game.press(.fireTorpedoSpread) }
                    .help("Fire every loaded tube that bears (Shift-Space).")
            }
            .buttonStyle(ConsoleButtonStyle(color: Theme.danger, compact: true))
            HStack(spacing: 6) {
                Button(ship.autoFire ? "AUTO-FIRE ON" : "AUTO-FIRE OFF") { game.press(.toggleAutoFire) }
                    .buttonStyle(ConsoleButtonStyle(color: Theme.good, active: ship.autoFire, compact: true))
                    .help("When on, beams fire by themselves whenever the target is in an arc (G).")
                Text("TORPS \(ship.torpedoAmmo)")
                    .font(Theme.mono(10, .semibold))
                    .foregroundColor(ship.torpedoAmmo > 0 ? Theme.text : Theme.danger)
                    .frame(width: 70)
            }
            HStack {
                Text("AIM AT")
                    .font(Theme.mono(9, .semibold))
                    .foregroundColor(Theme.dim)
                Spacer()
                if !scanned {
                    Text("scan target to unlock")
                        .font(Theme.mono(8.5))
                        .foregroundColor(Theme.faint)
                }
            }
            LazyVGrid(columns: gridColumns, spacing: 3) {
                ForEach(SubsystemTarget.allCases, id: \.rawValue) { sub in
                    Button(sub.label) { game.press(.setSubsystem(sub)) }
                        .buttonStyle(ConsoleButtonStyle(color: (sub == .hull || scanned) ? Theme.amber : Theme.faint,
                                                        active: ship.subsystemTarget == sub, compact: true))
                }
            }
        }
    }
}

struct WeaponRow: View {
    let ship: Ship
    let index: Int
    let target: Ship?

    var mount: WeaponMount { ship.weapons[index] }

    var shortLabel: String {
        mount.label
            .replacingOccurrences(of: "Torpedo Launcher", with: "Torpedo")
            .replacingOccurrences(of: "Beam Array", with: "Array")
            .replacingOccurrences(of: "Starboard", with: "Stbd")
    }

    var status: (String, Color) {
        let m = mount
        if !ship.weaponOperational(m) { return ("OFFLINE", Theme.danger) }
        if !m.hasAmmo { return ("EMPTY", Theme.danger) }
        if let t = target, t.isActive, t.team != .allied {
            let d = ship.position.distance(to: t.position) - t.radius * 0.5
            if !ship.inArc(m, point: t.position) { return ("NO ARC", Theme.faint) }
            if d > m.spec.range { return ("RANGE", Theme.faint) }
            return m.isReady ? ("BEARS", Theme.good) : ("CHARGING", Theme.accent)
        }
        return m.isReady ? ("READY", Theme.good) : ("CHARGING", Theme.accent)
    }

    var body: some View {
        let st = status
        let m = mount
        HStack(spacing: 6) {
            Text(shortLabel)
                .font(Theme.mono(9.5, .medium))
                .foregroundColor(Theme.text)
                .lineLimit(1)
                .frame(width: 106, alignment: .leading)
            if m.spec.isLauncher {
                HStack(spacing: 2) {
                    ForEach(0..<m.reload.count, id: \.self) { k in
                        Rectangle()
                            .fill(m.reload[k] <= 0 && m.hasAmmo ? Theme.good : Theme.faint.opacity(0.5))
                            .frame(width: 9, height: 6)
                    }
                }
                Spacer(minLength: 2)
                Text("\(m.ammo ?? 0)")
                    .font(Theme.mono(9))
                    .foregroundColor(Theme.dim)
            } else {
                SegmentBar(fraction: m.chargeFraction, color: m.isReady ? Theme.good : Theme.accent, segments: 10, height: 6)
            }
            Text(st.0)
                .font(Theme.mono(8.5, .semibold))
                .foregroundColor(st.1)
                .frame(width: 56, alignment: .trailing)
        }
    }
}

// MARK: - Contacts

struct ContactsPanel: View {
    @EnvironmentObject var game: GameController

    func contacts(near p: Ship) -> [Ship] {
        let list = game.sim.ships.filter { s in
            s.isActive && !s.isPlayer && (s.team == .allied || game.sim.canSee(.allied, s))
        }
        return list.sorted { a, b in
            a.position.distance(to: p.position) < b.position.distance(to: p.position)
        }
    }

    var body: some View {
        Panel(title: "CONTACTS", code: "SENSORS") {
            if let p = game.sim.player {
                let list = contacts(near: p)
                if list.isEmpty {
                    Text("No contacts on sensors.")
                        .font(Theme.mono(10))
                        .foregroundColor(Theme.dim)
                } else {
                    VStack(spacing: 3) {
                        ForEach(Array(list.prefix(9)), id: \.id) { s in
                            ContactRow(player: p, ship: s)
                        }
                    }
                }
            }
        }
    }
}

struct ContactRow: View {
    @EnvironmentObject var game: GameController
    let player: Ship
    let ship: Ship

    var body: some View {
        let isTarget = player.targetID == ship.id
        let color = ship.surrendered ? Theme.dim : Theme.teamColor(ship.team)
        Button {
            game.press(.selectTarget(ship.id))
        } label: {
            HStack(spacing: 6) {
                Circle()
                    .fill(color)
                    .frame(width: 6, height: 6)
                Text(ship.name)
                    .font(Theme.mono(9.5, isTarget ? .bold : .regular))
                    .foregroundColor(isTarget ? Theme.text : color)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Text(ship.cls.name.uppercased())
                    .font(Theme.mono(8.5))
                    .foregroundColor(Theme.dim)
                Text("\(Int(player.position.distance(to: ship.position)))")
                    .font(Theme.mono(9))
                    .foregroundColor(Theme.text)
                    .frame(width: 40, alignment: .trailing)
            }
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(isTarget ? color.opacity(0.14) : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Damage control

struct DamagePanel: View {
    @EnvironmentObject var game: GameController

    var body: some View {
        Panel(title: "DAMAGE CONTROL", code: "STN 06", accent: Theme.warn, fillHeight: true) {
            if let s = game.sim.player {
                DamageContent(ship: s)
            }
        }
    }
}

struct DamageContent: View {
    @EnvironmentObject var game: GameController
    let ship: Ship

    let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

    var body: some View {
        let f = ship.hullFraction
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Text("HULL")
                    .font(Theme.mono(9, .semibold))
                    .foregroundColor(Theme.dim)
                SegmentBar(fraction: f, color: Theme.fractionColor(f), segments: 30, height: 9)
                Text(percent(f))
                    .font(Theme.mono(12, .bold))
                    .foregroundColor(Theme.fractionColor(f))
                    .frame(width: 46, alignment: .trailing)
                Readout("CREW", "\(ship.crew)/\(ship.cls.crew)", labelWidth: 32)
                    .frame(width: 112, alignment: .leading)
                Readout("TEAMS", "\(ship.repairing.count)/\(ship.cls.repairTeams)", labelWidth: 38)
                    .frame(width: 84, alignment: .leading)
            }
            LazyVGrid(columns: columns, alignment: .leading, spacing: 3) {
                ForEach(Array(ship.systems.indices), id: \.self) { i in
                    SystemCell(ship: ship, index: i)
                }
            }
            Text("Click a system to make it the repair crews' priority.")
                .font(Theme.mono(8.5))
                .foregroundColor(Theme.faint)
        }
    }
}

struct SystemCell: View {
    @EnvironmentObject var game: GameController
    let ship: Ship
    let index: Int

    var body: some View {
        let sys = ship.systems[index]
        let f = sys.fraction
        let repairing = ship.repairing.contains(index)
        let priority = ship.repairPriority == index
        let icon = priority ? "star.fill" : (repairing ? "wrench.fill" : "circle.fill")
        let iconColor = priority ? Theme.amber : (repairing ? Theme.accent : Theme.fractionColor(f))
        Button {
            game.press(.setRepairPriority(priority ? nil : index))
        } label: {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 7))
                    .foregroundColor(iconColor)
                    .frame(width: 10)
                Text(sys.name)
                    .font(Theme.mono(9))
                    .foregroundColor(sys.isOffline ? Theme.danger : Theme.text)
                    .lineLimit(1)
                Spacer(minLength: 2)
                SegmentBar(fraction: f, color: Theme.fractionColor(f), segments: 8, height: 5)
                    .frame(width: 44)
                Text(percent(f))
                    .font(Theme.mono(9))
                    .foregroundColor(Theme.dim)
                    .frame(width: 32, alignment: .trailing)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Log

struct LogPanel: View {
    @EnvironmentObject var game: GameController

    var body: some View {
        let entries = Array(game.sim.log.suffix(80))
        Panel(title: "BRIDGE LOG", code: "REC", fillHeight: true) {
            ScrollViewReader { proxy in
                ScrollView(.vertical, showsIndicators: true) {
                    LazyVStack(alignment: .leading, spacing: 3) {
                        ForEach(entries) { e in
                            LogRow(entry: e)
                                .id(e.id)
                        }
                    }
                    .padding(.trailing, 8)
                }
                .onChange(of: entries.last?.id) { newID in
                    if let id = newID {
                        proxy.scrollTo(id, anchor: .bottom)
                    }
                }
                .onAppear {
                    if let id = entries.last?.id {
                        proxy.scrollTo(id, anchor: .bottom)
                    }
                }
            }
        }
    }
}

struct LogRow: View {
    let entry: LogEntry

    var categoryColor: Color {
        switch entry.category {
        case .helm: return Theme.accent
        case .tactical: return Theme.danger
        case .engineering: return Theme.amber
        case .science: return Theme.violet
        case .comms: return Theme.rgb(0x9CC8FF)
        case .damage: return Theme.warn
        case .command: return Theme.good
        }
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(formatClock(entry.time))
                .font(Theme.mono(9))
                .foregroundColor(Theme.faint)
            Text(entry.category.rawValue)
                .font(Theme.mono(8.5, .bold))
                .foregroundColor(categoryColor)
                .frame(width: 82, alignment: .leading)
            Text(entry.text)
                .font(Theme.mono(10))
                .foregroundColor(Theme.severityColor(entry.severity))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }
}
