// MenuViews.swift — title screen, campaign briefing room, skirmish setup,
// settings, the rules primer and the after-action debrief.

import SwiftUI
import AppKit

// MARK: - Animated backdrop

struct MenuBackdrop: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: false)) { timeline in
            Canvas(opaque: true) { ctx, size in
                let t = timeline.date.timeIntervalSinceReferenceDate
                drawBackdrop(&ctx, size: size, time: t)
            }
        }
        .ignoresSafeArea()
    }

    func drawBackdrop(_ ctx: inout GraphicsContext, size: CGSize, time t: Double) {
        let w = Double(size.width)
        let h = Double(size.height)
        ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Theme.space))
        // Nebula glow
        let nc = CGPoint(x: w * 0.72, y: h * 0.38)
        let nr = max(w, h) * 0.55
        ctx.fill(Path(ellipseIn: CGRect(x: Double(nc.x) - nr, y: Double(nc.y) - nr, width: nr * 2, height: nr * 2)),
                 with: .radialGradient(Gradient(colors: [Theme.rgb(0x2EC4B6, 0.10), Theme.rgb(0x9B5CFF, 0.05), Theme.rgb(0x000000, 0)]),
                                       center: nc, startRadius: 0, endRadius: CGFloat(nr)))
        // Drifting stars
        let T = StarField.tile
        for (li, layer) in StarField.layers.enumerated() {
            let speed = [6.0, 14.0, 30.0][li]
            var path = Path()
            for s in layer {
                var x = (s.x - t * speed).truncatingRemainder(dividingBy: T)
                if x < 0 { x += T }
                var tx = x
                while tx < w {
                    var ty = s.y
                    while ty < h {
                        path.addRect(CGRect(x: tx, y: ty, width: s.size, height: s.size))
                        ty += T
                    }
                    tx += T
                }
            }
            ctx.fill(path, with: .color(Color.white.opacity(0.25 + 0.2 * Double(li))))
        }
        // A cruiser chased across the sky by a raider, on a slow loop.
        let period = 46.0
        let k = (t.truncatingRemainder(dividingBy: period)) / period
        let x = -0.2 * w + k * 1.4 * w
        let y = h * 0.78 - k * h * 0.22
        drawSilhouette(&ctx, style: .sentinel, at: CGPoint(x: x, y: y), heading: -0.16, length: 120,
                       line: Theme.rgb(0xA9DCFF), fill: Theme.rgb(0x203448), engine: Theme.rgb(0x7FE8FF))
        let rx = x - 330
        let ry = y + 70
        drawSilhouette(&ctx, style: .jackal, at: CGPoint(x: rx, y: ry), heading: -0.25, length: 80,
                       line: Theme.rgb(0xFF8A5C), fill: Theme.rgb(0x3A1610), engine: Theme.rgb(0xFF9440))
        let phase = (t * 0.7).truncatingRemainder(dividingBy: 3)
        if phase < 0.25 {
            var g = ctx
            g.blendMode = .plusLighter
            var bolt = Path()
            let fx = rx + 40
            let fy = ry - 10
            let from = CGPoint(x: fx, y: fy)
            let to = CGPoint(x: fx + (x - fx) * phase * 4, y: fy + (y - fy) * phase * 4)
            bolt.move(to: from)
            bolt.addLine(to: to)
            g.stroke(bolt, with: .color(Theme.rgb(0xFF5A2A, 0.8)), lineWidth: 2)
        }
    }

    func drawSilhouette(_ ctx: inout GraphicsContext, style: HullStyle, at p: CGPoint, heading: Double, length L: Double,
                        line: Color, fill: Color, engine: Color) {
        var g = ctx
        g.translateBy(x: p.x, y: p.y)
        g.rotate(by: .radians(heading))
        var eg = g
        eg.blendMode = .plusLighter
        for e in ShipArt.engines(style) {
            let c = CGPoint(x: Double(e.x) * L, y: Double(e.y) * L)
            let r = L * 0.08
            eg.fill(Path(ellipseIn: CGRect(x: Double(c.x) - r * 2, y: Double(c.y) - r * 2, width: r * 4, height: r * 4)),
                    with: .radialGradient(Gradient(colors: [engine.opacity(0.7), engine.opacity(0)]),
                                          center: c, startRadius: 0, endRadius: CGFloat(r * 2)))
        }
        var h = g
        h.scaleBy(x: CGFloat(L), y: CGFloat(L))
        h.fill(ShipArt.hull(style), with: .color(fill))
        h.stroke(ShipArt.details(style), with: .color(line.opacity(0.4)), lineWidth: CGFloat(0.8 / L))
        h.stroke(ShipArt.hull(style), with: .color(line), lineWidth: CGFloat(1.4 / L))
    }
}

struct ScreenHeader: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(Theme.mono(20, .bold))
                .tracking(4)
                .foregroundColor(Theme.text)
            Text(subtitle)
                .font(Theme.mono(11))
                .foregroundColor(Theme.accent)
        }
    }
}

// MARK: - Title screen

struct MainMenuView: View {
    @EnvironmentObject var model: AppModel

    let lore = "The Meridian Compact holds the frontier known as the Drift. Beyond its border beacons, the war-clans of the Kharsk Hegemony raid for glory, the Veyl Ascendancy watches from behind its shrouds, and corsairs prey on anything slow enough to catch. You have the conn."

    var body: some View {
        ZStack {
            MenuBackdrop()
            VStack(spacing: 12) {
                Spacer()
                Text("STARBRIDGE")
                    .font(.system(size: 64, weight: .heavy, design: .monospaced))
                    .tracking(14)
                    .foregroundColor(Theme.text)
                Text("STARSHIP TACTICAL COMMAND")
                    .font(Theme.mono(14, .semibold))
                    .tracking(6)
                    .foregroundColor(Theme.accent)
                Text(lore)
                    .font(Theme.mono(11))
                    .foregroundColor(Theme.dim)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 640)
                    .padding(.top, 6)
                VStack(spacing: 10) {
                    Button("CAMPAIGN") { model.screen = .missions }
                        .buttonStyle(MenuButtonStyle(prominent: true))
                    Button("SKIRMISH") { model.screen = .skirmish }
                    Button("HOW TO PLAY") { model.showHowTo() }
                    Button("SETTINGS") { model.screen = .settings }
                    Button("QUIT") { NSApp.terminate(nil) }
                        .buttonStyle(MenuButtonStyle(color: Theme.dim))
                }
                .buttonStyle(MenuButtonStyle())
                .padding(.top, 20)
                Spacer()
                Text("An original setting. All ships, factions and names are fictional.")
                    .font(Theme.mono(9))
                    .foregroundColor(Theme.faint)
                    .padding(.bottom, 14)
            }
        }
    }
}

// MARK: - Campaign

struct MissionSelectView: View {
    @EnvironmentObject var model: AppModel

    var selected: ScenarioInfo {
        ScenarioLibrary.campaign.first { $0.id == model.selectedMissionID } ?? ScenarioLibrary.campaign[0]
    }

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                ScreenHeader(title: "CAMPAIGN", subtitle: "Patrols of the Drift")
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 6) {
                        ForEach(Array(ScenarioLibrary.campaign.enumerated()), id: \.element.id) { item in
                            MissionRow(index: item.offset, info: item.element,
                                       selected: item.element.id == model.selectedMissionID,
                                       best: model.bestRating(item.element.id))
                        }
                    }
                }
                Spacer(minLength: 0)
                Button("‹  MAIN MENU") { model.screen = .menu }
                    .buttonStyle(MenuButtonStyle(color: Theme.dim))
            }
            .padding(22)
            .frame(width: 380)
            .background(Theme.panel)
            .overlay(alignment: .trailing) {
                Rectangle().fill(Theme.border).frame(width: 1)
            }
            BriefingView(info: selected)
        }
    }
}

struct MissionRow: View {
    @EnvironmentObject var model: AppModel
    let index: Int
    let info: ScenarioInfo
    let selected: Bool
    let best: Int

    var body: some View {
        Button {
            model.selectedMissionID = info.id
        } label: {
            HStack(spacing: 10) {
                Text(index < 9 ? "0\(index + 1)" : "\(index + 1)")
                    .font(Theme.mono(18, .bold))
                    .foregroundColor(selected ? Theme.accent : Theme.faint)
                    .frame(width: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(info.title.uppercased())
                        .font(Theme.mono(12, .bold))
                        .foregroundColor(selected ? Theme.text : Theme.dim)
                    Text(info.subtitle)
                        .font(Theme.mono(9.5))
                        .foregroundColor(Theme.dim)
                }
                Spacer()
                if best > 0 {
                    HStack(spacing: 1) {
                        ForEach(0..<4, id: \.self) { i in
                            Image(systemName: i < best ? "star.fill" : "star")
                                .font(.system(size: 9))
                                .foregroundColor(i < best ? Theme.amber : Theme.faint)
                        }
                    }
                }
            }
            .padding(10)
            .background(NotchedRect(notch: 8).fill(selected ? Theme.accent.opacity(0.10) : Theme.panelHi.opacity(0.5)))
            .overlay(NotchedRect(notch: 8).stroke(selected ? Theme.accent.opacity(0.7) : Theme.border, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct BriefingView: View {
    @EnvironmentObject var model: AppModel
    @AppStorage(SettingsKey.difficulty) var difficultyRaw = 1
    let info: ScenarioInfo

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        TagLabel(text: "MISSION BRIEFING", color: Theme.amber)
                        Text(info.title.uppercased())
                            .font(Theme.mono(28, .heavy))
                            .tracking(4)
                            .foregroundColor(Theme.text)
                        Text(info.subtitle)
                            .font(Theme.mono(12))
                            .foregroundColor(Theme.accent)
                    }
                    Text(info.briefing)
                        .font(.system(size: 14, weight: .regular, design: .serif))
                        .foregroundColor(Theme.text)
                        .lineSpacing(5)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: 680, alignment: .leading)
                    BriefingSection(title: "OBJECTIVES") {
                        ForEach(info.objectives, id: \.self) { o in
                            HStack(alignment: .top, spacing: 8) {
                                Text("▸").foregroundColor(Theme.amber)
                                Text(o)
                                    .foregroundColor(Theme.text)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .font(Theme.mono(11))
                        }
                    }
                    BriefingSection(title: "FORCES") {
                        Text(info.forces)
                            .font(Theme.mono(11))
                            .foregroundColor(Theme.text)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    BriefingSection(title: "TACTICAL ADVICE") {
                        Text(info.tip)
                            .font(Theme.mono(11))
                            .foregroundColor(Theme.good)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(32)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Rectangle().fill(Theme.border).frame(height: 1)
            HStack(spacing: 16) {
                Text("DIFFICULTY")
                    .font(Theme.mono(10, .bold))
                    .foregroundColor(Theme.dim)
                Picker("", selection: $difficultyRaw) {
                    ForEach(Difficulty.allCases, id: \.rawValue) { d in
                        Text(d.label).tag(d.rawValue)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 300)
                Text((Difficulty(rawValue: difficultyRaw) ?? .commander).summary)
                    .font(Theme.mono(9.5))
                    .foregroundColor(Theme.dim)
                    .lineLimit(2)
                Spacer()
                Button("BEGIN MISSION") {
                    model.start(info)
                }
                .buttonStyle(MenuButtonStyle(prominent: true))
            }
            .padding(.horizontal, 32)
            .padding(.vertical, 18)
            .background(Theme.panel)
        }
    }
}

struct BriefingSection<Content: View>: View {
    let title: String
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(Theme.mono(10, .bold))
                .tracking(2)
                .foregroundColor(Theme.dim)
            content()
        }
    }
}

// MARK: - Skirmish

struct SkirmishSetupView: View {
    @EnvironmentObject var model: AppModel
    @AppStorage(SettingsKey.difficulty) var difficultyRaw = 1

    var playerClass: ShipClass { ShipCatalog.byID(model.skirmish.playerClassID) }

    var seedText: Binding<String> {
        Binding(get: { String(model.skirmish.seed) },
                set: { v in
                    let digits = v.filter { $0.isNumber }
                    if let n = UInt64(digits.prefix(12)) { model.skirmish.seed = n }
                })
    }

    var alliesText: String {
        let n = model.skirmish.allies
        if n == 0 { return "None — you fight alone" }
        return n == 1 ? "1 Compact escort" : "\(n) Compact escorts"
    }

    var enemiesText: String {
        let n = model.skirmish.enemyCount
        return n == 1 ? "1 ship" : "\(n) ships"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            ScrollView(.vertical) {
                HStack(alignment: .top, spacing: 30) {
                    leftColumn
                        .frame(maxWidth: .infinity, alignment: .leading)
                    rightColumn
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 32)
                .padding(.bottom, 20)
            }
            Rectangle().fill(Theme.border).frame(height: 1)
            footer
        }
    }

    var header: some View {
        HStack {
            ScreenHeader(title: "SKIRMISH", subtitle: "Build your own engagement")
            Spacer()
            Button("‹  MAIN MENU") { model.screen = .menu }
                .buttonStyle(MenuButtonStyle(color: Theme.dim))
        }
        .padding(.horizontal, 32)
        .padding(.top, 26)
        .padding(.bottom, 16)
    }

    var leftColumn: some View {
        VStack(alignment: .leading, spacing: 18) {
            SetupRow(title: "YOUR SHIP") {
                Picker("", selection: $model.skirmish.playerClassID) {
                    ForEach(ShipCatalog.playable, id: \.id) { c in
                        Text(c.name + " " + c.role).tag(c.id)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                Text(playerClass.summary)
                    .font(Theme.mono(10))
                    .foregroundColor(Theme.dim)
                    .fixedSize(horizontal: false, vertical: true)
            }
            SetupRow(title: "SHIP NAME") {
                TextField("MCS Lodestar", text: $model.skirmish.playerName)
                    .textFieldStyle(.roundedBorder)
                    .font(Theme.mono(12))
                    .frame(width: 280)
            }
            SetupRow(title: "ALLIES") {
                Stepper(value: $model.skirmish.allies, in: 0...3) {
                    Text(alliesText)
                        .font(Theme.mono(11))
                        .foregroundColor(Theme.text)
                }
            }
            SetupRow(title: "BATTLEFIELD") {
                Picker("", selection: $model.skirmish.environment) {
                    ForEach(SkirmishConfig.Environment.allCases, id: \.rawValue) { e in
                        Text(e.label).tag(e)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }
        }
    }

    var rightColumn: some View {
        VStack(alignment: .leading, spacing: 18) {
            SetupRow(title: "OPPOSITION") {
                Picker("", selection: $model.skirmish.opposition) {
                    ForEach(SkirmishConfig.Opposition.allCases, id: \.rawValue) { o in
                        Text(o.label).tag(o)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }
            SetupRow(title: "ENEMY SHIPS") {
                Stepper(value: $model.skirmish.enemyCount, in: 1...6) {
                    Text(enemiesText)
                        .font(Theme.mono(11))
                        .foregroundColor(Theme.text)
                }
            }
            SetupRow(title: "ENEMY CLASS") {
                Picker("", selection: $model.skirmish.enemyWeight) {
                    Text("Light").tag(0)
                    Text("Standard").tag(1)
                    Text("Heavy").tag(2)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }
            SetupRow(title: "DIFFICULTY") {
                Picker("", selection: $difficultyRaw) {
                    ForEach(Difficulty.allCases, id: \.rawValue) { d in
                        Text(d.label).tag(d.rawValue)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }
            SetupRow(title: "SEED") {
                HStack(spacing: 8) {
                    TextField("Seed", text: seedText)
                        .textFieldStyle(.roundedBorder)
                        .font(Theme.mono(12))
                        .frame(width: 150)
                    Button("RANDOMIZE") {
                        model.skirmish.seed = UInt64.random(in: 1...999_999)
                    }
                    .buttonStyle(ConsoleButtonStyle(compact: true))
                    .frame(width: 100)
                }
            }
        }
    }

    var footer: some View {
        HStack {
            Text(ScenarioLibrary.skirmish(model.skirmish).briefing)
                .font(Theme.mono(11))
                .foregroundColor(Theme.dim)
                .lineLimit(2)
            Spacer()
            Button("ENGAGE") {
                model.startSkirmish()
            }
            .buttonStyle(MenuButtonStyle(prominent: true))
        }
        .padding(.horizontal, 32)
        .padding(.vertical, 18)
        .background(Theme.panel)
    }
}

struct SetupRow<Content: View>: View {
    let title: String
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title)
                .font(Theme.mono(10, .bold))
                .tracking(2)
                .foregroundColor(Theme.accent)
            content()
        }
    }
}

// MARK: - Settings

struct SettingsView: View {
    @EnvironmentObject var model: AppModel
    @AppStorage(SettingsKey.volume) var volume = 0.8
    @AppStorage(SettingsKey.ambient) var ambient = true
    @AppStorage(SettingsKey.voice) var voice = false
    @AppStorage(SettingsKey.shake) var shake = true
    @AppStorage(SettingsKey.highEffects) var highEffects = true
    @AppStorage(SettingsKey.difficulty) var difficultyRaw = 1
    @State var confirmReset = false

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack {
                ScreenHeader(title: "SETTINGS", subtitle: "Sound, effects and difficulty")
                Spacer()
                Button("‹  MAIN MENU") { model.screen = .menu }
                    .buttonStyle(MenuButtonStyle(color: Theme.dim))
            }
            VStack(alignment: .leading, spacing: 16) {
                SetupRow(title: "MASTER VOLUME") {
                    HStack {
                        Slider(value: $volume, in: 0...1)
                            .tint(Theme.accent)
                            .frame(width: 280)
                        Button("TEST") { model.sound.play(.beam) }
                            .buttonStyle(ConsoleButtonStyle(compact: true))
                            .frame(width: 60)
                    }
                }
                SetupRow(title: "AUDIO") {
                    Toggle("Bridge ambience (low engine hum)", isOn: $ambient)
                    Toggle("Bridge crew voice callouts (uses the system voice)", isOn: $voice)
                }
                SetupRow(title: "VISUALS") {
                    Toggle("Screen shake when the ship is hit", isOn: $shake)
                    Toggle("Full particle effects (turn off on slower Macs)", isOn: $highEffects)
                }
                SetupRow(title: "DIFFICULTY") {
                    Picker("", selection: $difficultyRaw) {
                        ForEach(Difficulty.allCases, id: \.rawValue) { d in
                            Text(d.label).tag(d.rawValue)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 320)
                    Text((Difficulty(rawValue: difficultyRaw) ?? .commander).summary)
                        .font(Theme.mono(10))
                        .foregroundColor(Theme.dim)
                }
                SetupRow(title: "CAMPAIGN PROGRESS") {
                    Button(confirmReset ? "CLICK AGAIN TO CONFIRM" : "RESET MISSION RATINGS") {
                        if confirmReset {
                            for s in ScenarioLibrary.campaign {
                                UserDefaults.standard.removeObject(forKey: "best." + s.id)
                            }
                            confirmReset = false
                        } else {
                            confirmReset = true
                        }
                    }
                    .buttonStyle(ConsoleButtonStyle(color: Theme.danger, active: confirmReset, compact: false))
                    .frame(width: 240)
                }
            }
            .toggleStyle(.checkbox)
            .font(Theme.mono(11))
            .foregroundColor(Theme.text)
            Spacer()
        }
        .padding(32)
        .onChange(of: volume) { v in
            model.sound.setVolume(v)
        }
    }
}

// MARK: - How to play

struct HowToPlayView: View {
    @EnvironmentObject var model: AppModel

    struct Topic: Identifiable {
        let id = UUID()
        let title: String
        let body: String
    }

    static let sections: [Topic] = [
        Topic(title: "YOUR SHIP", body: "You command from the bridge. The tactical plot in the middle shows everything your sensors can see; the stations around it are your officers. Time runs continuously, but you can pause (P) at any moment and still give orders, or slow time down with [."),
        Topic(title: "SHIELDS HAVE FOUR SIDES", body: "Every ship has fore, aft, port and starboard shields. Damage lands on whichever facing points at the attacker. A facing only recharges after two seconds without being hit, so the heart of starship combat is turning: show the enemy a fresh shield while your battered one recovers, and manoeuvre to strike the side of theirs that's already down. Reinforce a facing (1–4) to raise it by a quarter and speed its recharge at the cost of the others."),
        Topic(title: "POWER", body: "The reactor feeds four channels: engines, weapons, shields and systems. Four pips in a channel is normal output; eight is double. Weapons pips set how fast beams recharge and tubes reload, shield pips set regeneration, engine pips set speed and turning, and systems pips drive sensors, scans, accuracy and repairs. Presets (6–9) switch quickly between balanced, attack, defense and speed. Overload (O) boosts everything by 25% while the reactor heats up; let it reach 100% and it trips and damages the core."),
        Topic(title: "WEAPONS", body: "Beam arrays hit instantly when the target is inside their arc; they lose accuracy and punch toward maximum range. With auto-fire on (G) they shoot whenever they bear. Torpedoes fire from narrow bow and stern tubes, track their target, and hit hard — a spread (Shift-Space) empties every loaded tube at once. Kharsk pulse cannons fire bursts of bolts that can be dodged; Veyl ion lances strip shields; corsair missile swarms chase you down."),
        Topic(title: "SCIENCE", body: "Scan a target (C) to see its exact condition and unlock subsystem targeting (V): aim at their weapons, engines, shields, reactor or sensors. A reactor knocked to zero starts a core breach — a ship that can't repair or eject its core in time explodes violently, so keep your distance. The Veyl hide under shrouds: they are invisible beyond close range but must drop the shroud to fire. A sensor sweep (B) reveals hidden ships for six seconds. Nebulae blind sensors and slow shield recharge for everyone inside."),
        Topic(title: "DAMAGE CONTROL", body: "Hits that get through the shields damage the hull, kill crew and knock out systems near the impact. Repair teams fix the worst damage automatically; click a system to make it their priority. Systems under 20% are offline. If the hull reaches zero, the ship is lost."),
        Topic(title: "COMMUNICATIONS AND RETREAT", body: "Hail a target (H) to demand its surrender. Corsairs often give up when badly hurt; the Kharsk answer with insults (and sometimes a ramming run); the Veyl simply vanish. If a fight turns against you, charge the jump drive (J) and jump out — but it takes ten seconds, doesn't work inside a nebula, and some missions count leaving as failure.")
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                ScreenHeader(title: "HOW TO PLAY", subtitle: "A primer for new captains")
                Spacer()
                Button("‹  BACK") { model.screen = model.howToReturn }
                    .buttonStyle(MenuButtonStyle(color: Theme.dim))
            }
            .padding(.horizontal, 32)
            .padding(.top, 26)
            .padding(.bottom, 16)
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 20) {
                    ForEach(HowToPlayView.sections) { s in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(s.title)
                                .font(Theme.mono(11, .bold))
                                .tracking(2)
                                .foregroundColor(Theme.accent)
                            Text(s.body)
                                .font(.system(size: 13, design: .serif))
                                .foregroundColor(Theme.text)
                                .lineSpacing(4)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: 820, alignment: .leading)
                        }
                    }
                    Text("KEYBOARD")
                        .font(Theme.mono(11, .bold))
                        .tracking(2)
                        .foregroundColor(Theme.accent)
                        .padding(.top, 8)
                    KeyReference()
                        .frame(maxWidth: 1000, alignment: .leading)
                }
                .padding(.horizontal, 32)
                .padding(.bottom, 32)
            }
        }
    }
}

// MARK: - Debrief

struct DebriefView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        if let r = model.lastResult {
            DebriefContent(result: r)
        } else {
            MainMenuView()
        }
    }
}

struct DebriefContent: View {
    @EnvironmentObject var model: AppModel
    let result: BattleResult

    var color: Color {
        switch result.outcome.kind {
        case .victory: return Theme.good
        case .defeat: return Theme.danger
        case .withdrawal: return Theme.amber
        }
    }

    var nextMission: ScenarioInfo? {
        guard result.skirmish == nil, result.outcome.kind == .victory,
              let i = ScenarioLibrary.campaign.firstIndex(where: { $0.id == result.info.id }),
              i + 1 < ScenarioLibrary.campaign.count else { return nil }
        return ScenarioLibrary.campaign[i + 1]
    }

    var accuracy: String {
        let s = result.stats
        guard s.shotsFired > 0 else { return "—" }
        return percent(Double(s.hits) / Double(s.shotsFired))
    }

    var body: some View {
        ZStack {
            MenuBackdrop()
                .opacity(0.6)
            VStack(spacing: 18) {
                Spacer()
                TagLabel(text: "AFTER-ACTION REPORT · \(result.info.title.uppercased())", color: Theme.dim)
                Text(result.outcome.title)
                    .font(.system(size: 52, weight: .heavy, design: .monospaced))
                    .tracking(10)
                    .foregroundColor(color)
                Text(result.outcome.detail)
                    .font(.system(size: 15, design: .serif))
                    .foregroundColor(Theme.text)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 640)
                HStack(spacing: 8) {
                    if result.ratingLevel >= 0 {
                        ForEach(0..<4, id: \.self) { i in
                            Image(systemName: i <= result.ratingLevel ? "star.fill" : "star")
                                .foregroundColor(i <= result.ratingLevel ? Theme.amber : Theme.faint)
                        }
                    }
                    Text(result.rating.uppercased())
                        .font(Theme.mono(13, .bold))
                        .tracking(2)
                        .foregroundColor(Theme.amber)
                }
                statsGrid
                    .padding(.top, 6)
                HStack(spacing: 12) {
                    if let next = nextMission {
                        Button("NEXT MISSION ›") {
                            model.selectedMissionID = next.id
                            model.screen = .missions
                        }
                        .buttonStyle(MenuButtonStyle(prominent: true))
                    }
                    Button(result.outcome.kind == .victory ? "PLAY AGAIN" : "TRY AGAIN") {
                        model.retry()
                    }
                    .buttonStyle(MenuButtonStyle(color: Theme.amber, prominent: nextMission == nil))
                    Button(result.skirmish == nil ? "MISSIONS" : "SKIRMISH SETUP") {
                        model.screen = result.skirmish == nil ? .missions : .skirmish
                    }
                    .buttonStyle(MenuButtonStyle())
                    Button("MAIN MENU") {
                        model.screen = .menu
                    }
                    .buttonStyle(MenuButtonStyle(color: Theme.dim))
                }
                .padding(.top, 10)
                Spacer()
            }
            .padding(30)
        }
    }

    var statsGrid: some View {
        let s = result.stats
        let c = result.counters
        return HStack(alignment: .top, spacing: 36) {
            VStack(alignment: .leading, spacing: 6) {
                StatLine(label: "SHIP", value: result.shipName)
                StatLine(label: "CLASS", value: result.shipClass)
                StatLine(label: "HULL", value: percent(result.hullFraction))
                StatLine(label: "CREW LOST", value: "\(result.crewLost) of \(result.crewTotal)")
                StatLine(label: "DURATION", value: formatClock(result.duration))
            }
            VStack(alignment: .leading, spacing: 6) {
                StatLine(label: "DAMAGE DEALT", value: "\(Int(s.damageDealt))")
                StatLine(label: "DAMAGE TAKEN", value: "\(Int(s.damageTaken))")
                StatLine(label: "ACCURACY", value: accuracy)
                StatLine(label: "TORPEDOES", value: "\(s.torpedoesFired)")
                StatLine(label: "KILLS", value: "\(s.kills)")
            }
            VStack(alignment: .leading, spacing: 6) {
                StatLine(label: "ENEMIES DESTROYED", value: "\(c.enemiesDestroyed)")
                StatLine(label: "SURRENDERED", value: "\(c.enemiesSurrendered)")
                StatLine(label: "FLED", value: "\(c.enemiesFled)")
                StatLine(label: "ALLIES LOST", value: "\(c.alliesLost)")
                StatLine(label: "DIFFICULTY", value: result.difficulty.label)
            }
        }
        .padding(20)
        .background(NotchedRect(notch: 12).fill(Theme.panel.opacity(0.92)))
        .overlay(NotchedRect(notch: 12).stroke(Theme.border, lineWidth: 1))
    }
}

struct StatLine: View {
    let label: String
    let value: String

    var body: some View {
        HStack(spacing: 10) {
            Text(label)
                .font(Theme.mono(9.5, .semibold))
                .foregroundColor(Theme.dim)
                .frame(width: 130, alignment: .leading)
            Text(value)
                .font(Theme.mono(11, .medium))
                .foregroundColor(Theme.text)
        }
    }
}
