// BattleView.swift — the bridge: tactical plot in the middle, stations around
// it, and the pause, help and result overlays.

import SwiftUI

struct BattleView: View {
    @EnvironmentObject var game: GameController

    var body: some View {
        VStack(spacing: 0) {
            TopBar()
            HStack(alignment: .top, spacing: 6) {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 6) {
                        HelmPanel()
                        EngineeringPanel()
                        ShieldsPanel()
                    }
                }
                .frame(width: 276)
                TacticalView()
                    .clipShape(Rectangle())
                    .overlay(Rectangle().stroke(Theme.border, lineWidth: 1))
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 6) {
                        TargetPanel()
                        WeaponsPanel()
                        ContactsPanel()
                    }
                }
                .frame(width: 306)
            }
            .padding(.horizontal, 6)
            .padding(.top, 6)
            HStack(alignment: .top, spacing: 6) {
                DamagePanel()
                LogPanel()
                    .frame(width: 560)
            }
            .frame(height: 178)
            .padding(6)
        }
        .overlay(BattleOverlays())
    }
}

struct TacticalView: View {
    @EnvironmentObject var game: GameController

    var body: some View {
        ZStack {
            TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: false)) { timeline in
                Canvas(opaque: true) { ctx, size in
                    game.viewSize = size
                    let renderer = TacticalRenderer(game: game, size: size,
                                                    time: timeline.date.timeIntervalSinceReferenceDate)
                    renderer.draw(&ctx)
                }
            }
            TacticalInputLayer(game: game)
        }
    }
}

// MARK: - Top bar

struct TopBar: View {
    @EnvironmentObject var game: GameController

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 1) {
                Text(game.info.title.uppercased())
                    .font(Theme.mono(12, .bold))
                    .tracking(2)
                    .foregroundColor(Theme.text)
                Text(game.info.subtitle)
                    .font(Theme.mono(9))
                    .foregroundColor(Theme.dim)
            }
            Rectangle().fill(Theme.border).frame(width: 1, height: 26)
            HStack(spacing: 6) {
                Image(systemName: "scope")
                    .foregroundColor(Theme.amber)
                Text(game.sim.objectiveLine)
                    .font(Theme.mono(11, .medium))
                    .foregroundColor(Theme.amber)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            AlertBadge(contact: game.sim.enemiesInContact, blink: (game.hudTick / 5) % 2 == 0)
            Text(formatClock(game.sim.time))
                .font(Theme.mono(13, .semibold))
                .foregroundColor(Theme.text)
                .frame(width: 52)
            HStack(spacing: 3) {
                ForEach(game.timeScales, id: \.self) { s in
                    Button(s < 1 ? "½×" : "\(Int(s))×") {
                        game.timeScale = s
                    }
                    .buttonStyle(ConsoleButtonStyle(active: game.timeScale == s, compact: true))
                    .frame(width: 34)
                }
            }
            Button(game.paused ? "RESUME" : "PAUSE") {
                game.togglePause()
            }
            .buttonStyle(ConsoleButtonStyle(color: Theme.amber, active: game.paused, compact: true))
            .frame(width: 66)
            Button("HELP") {
                game.showHelp = true
            }
            .buttonStyle(ConsoleButtonStyle(compact: true))
            .frame(width: 50)
            Button("MENU") {
                game.showPauseMenu = true
            }
            .buttonStyle(ConsoleButtonStyle(compact: true))
            .frame(width: 50)
        }
        .padding(.horizontal, 12)
        .frame(height: 46)
        .background(Theme.panel)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Theme.border).frame(height: 1)
        }
    }
}

struct AlertBadge: View {
    let contact: Bool
    let blink: Bool

    var body: some View {
        let lit = contact && blink
        Text(contact ? "RED ALERT" : "CONDITION GREEN")
            .font(Theme.mono(10, .bold))
            .tracking(1.5)
            .foregroundColor(contact ? (lit ? Theme.background : Theme.danger) : Theme.good)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(RoundedRectangle(cornerRadius: 2).fill(lit ? Theme.danger : Color.clear))
            .overlay(RoundedRectangle(cornerRadius: 2).stroke(contact ? Theme.danger : Theme.good.opacity(0.6), lineWidth: 1))
    }
}

// MARK: - Overlays

struct BattleOverlays: View {
    @EnvironmentObject var game: GameController

    var body: some View {
        ZStack {
            if let o = game.sim.outcome {
                OutcomeBanner(outcome: o)
                    .allowsHitTesting(false)
            } else if game.paused && !game.showPauseMenu && !game.showHelp {
                Text("PAUSED — press P to resume")
                    .font(Theme.mono(13, .bold))
                    .tracking(2)
                    .foregroundColor(Theme.amber)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Theme.panel.opacity(0.9))
                    .overlay(Rectangle().stroke(Theme.amber.opacity(0.6), lineWidth: 1))
                    .allowsHitTesting(false)
            }
            if let p = game.sim.player, let t = p.coreBreachTimer, game.sim.outcome == nil {
                CoreBreachBanner(seconds: t)
            }
            if game.showPauseMenu {
                PauseMenu()
            }
            if game.showHelp {
                HelpOverlay()
            }
        }
    }
}

struct CoreBreachBanner: View {
    @EnvironmentObject var game: GameController
    let seconds: Double

    var body: some View {
        VStack {
            HStack(spacing: 14) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundColor(Theme.danger)
                Text("CORE BREACH IN \(String(format: "%.1f", max(0, seconds))) s")
                    .font(Theme.mono(14, .bold))
                    .foregroundColor(Theme.danger)
                Text("Repair the reactor above 15% or eject the core.")
                    .font(Theme.mono(10))
                    .foregroundColor(Theme.text)
                Button("EJECT CORE") {
                    game.press(.ejectCore)
                }
                .buttonStyle(ConsoleButtonStyle(color: Theme.danger, active: true, compact: false))
                .frame(width: 120)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Theme.panel.opacity(0.95))
            .overlay(Rectangle().stroke(Theme.danger, lineWidth: 1.5))
            .padding(.top, 64)
            Spacer()
        }
    }
}

struct OutcomeBanner: View {
    let outcome: Outcome

    var color: Color {
        switch outcome.kind {
        case .victory: return Theme.good
        case .defeat: return Theme.danger
        case .withdrawal: return Theme.amber
        }
    }

    var body: some View {
        VStack(spacing: 8) {
            Text(outcome.title)
                .font(.system(size: 40, weight: .heavy, design: .monospaced))
                .tracking(8)
                .foregroundColor(color)
            Text(outcome.detail)
                .font(Theme.mono(12))
                .foregroundColor(Theme.text)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 560)
        }
        .padding(24)
        .background(Theme.panel.opacity(0.88))
        .overlay(Rectangle().stroke(color.opacity(0.7), lineWidth: 1))
    }
}

struct PauseMenu: View {
    @EnvironmentObject var game: GameController
    @EnvironmentObject var model: AppModel
    @AppStorage(SettingsKey.volume) var volume = 0.8

    var body: some View {
        ZStack {
            Color.black.opacity(0.55)
                .ignoresSafeArea()
                .onTapGesture {
                    game.showPauseMenu = false
                }
            VStack(spacing: 12) {
                Text("PAUSED")
                    .font(Theme.mono(22, .bold))
                    .tracking(5)
                    .foregroundColor(Theme.text)
                Text(game.info.title + " · " + game.difficulty.label)
                    .font(Theme.mono(11))
                    .foregroundColor(Theme.dim)
                VStack(spacing: 8) {
                    Button("RESUME") {
                        game.showPauseMenu = false
                    }
                    .buttonStyle(MenuButtonStyle(prominent: true))
                    Button("HOW TO PLAY") {
                        game.showHelp = true
                    }
                    Button("RESTART MISSION") {
                        model.restartCurrent()
                    }
                    .buttonStyle(MenuButtonStyle(color: Theme.amber))
                    Button("ABANDON MISSION") {
                        game.abort()
                    }
                    .buttonStyle(MenuButtonStyle(color: Theme.danger))
                }
                .buttonStyle(MenuButtonStyle())
                .padding(.top, 6)
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("VOLUME")
                            .font(Theme.mono(10, .semibold))
                            .foregroundColor(Theme.dim)
                            .frame(width: 60, alignment: .leading)
                        Slider(value: $volume, in: 0...1)
                            .tint(Theme.accent)
                    }
                    Toggle("Bridge crew voice callouts", isOn: Binding(get: { game.voiceEnabled }, set: { game.setVoice($0) }))
                        .font(Theme.mono(10))
                        .toggleStyle(.checkbox)
                }
                .frame(width: 260)
                .padding(.top, 8)
            }
            .padding(26)
            .background(NotchedRect(notch: 14).fill(Theme.panel))
            .overlay(NotchedRect(notch: 14).stroke(Theme.border, lineWidth: 1))
        }
        .onChange(of: volume) { v in
            model.sound.setVolume(v)
        }
    }
}

struct HelpOverlay: View {
    @EnvironmentObject var game: GameController

    var body: some View {
        ZStack {
            Color.black.opacity(0.6)
                .ignoresSafeArea()
                .onTapGesture {
                    game.showHelp = false
                }
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("BRIDGE CONTROLS")
                        .font(Theme.mono(16, .bold))
                        .tracking(3)
                        .foregroundColor(Theme.text)
                    Spacer()
                    Button("CLOSE") {
                        game.showHelp = false
                    }
                    .buttonStyle(ConsoleButtonStyle(compact: true))
                    .frame(width: 70)
                }
                KeyReference()
                Text("The simulation is paused while this screen is open. Press Esc or ? to return.")
                    .font(Theme.mono(10))
                    .foregroundColor(Theme.dim)
            }
            .padding(24)
            .frame(maxWidth: 900)
            .background(NotchedRect(notch: 14).fill(Theme.panel))
            .overlay(NotchedRect(notch: 14).stroke(Theme.border, lineWidth: 1))
            .padding(40)
        }
    }
}

/// The full keyboard map, shared by the in-battle help and the How to Play screen.
struct KeyReference: View {
    struct Entry: Identifiable {
        let id = UUID()
        let keys: String
        let action: String
    }

    static let helm: [Entry] = [
        Entry(keys: "A / D  or  ← / →", action: "Turn to port / starboard (hold)"),
        Entry(keys: "W / S  or  ↑ / ↓", action: "Throttle up / down 10%"),
        Entry(keys: "Shift-W", action: "Full ahead"),
        Entry(keys: "X", action: "All stop"),
        Entry(keys: "Click / right-click", action: "Steer toward a point on the plot"),
        Entry(keys: "Q", action: "Pursue target"),
        Entry(keys: "R", action: "Orbit target at beam range (again to reverse)"),
        Entry(keys: "E", action: "Evasive pattern on / off"),
        Entry(keys: "J", action: "Charge jump drive; again to jump out")
    ]

    static let tactical: [Entry] = [
        Entry(keys: "Click a ship", action: "Select it as the target"),
        Entry(keys: "T", action: "Target nearest hostile"),
        Entry(keys: "Tab / Shift-Tab", action: "Cycle hostile targets"),
        Entry(keys: "F", action: "Fire every beam that bears"),
        Entry(keys: "G", action: "Beam auto-fire on / off"),
        Entry(keys: "Space", action: "Fire a torpedo"),
        Entry(keys: "Shift-Space", action: "Torpedo spread (every loaded tube)"),
        Entry(keys: "V", action: "Cycle subsystem to aim at (needs a scan)"),
        Entry(keys: "C", action: "Scan target"),
        Entry(keys: "B", action: "Sensor sweep — reveals shrouded ships"),
        Entry(keys: "H", action: "Hail target (demand surrender)")
    ]

    static let ship: [Entry] = [
        Entry(keys: "1 / 2 / 3 / 4", action: "Reinforce fore / port / starboard / aft shields"),
        Entry(keys: "5", action: "Balance shields"),
        Entry(keys: "6 / 7 / 8 / 9", action: "Power: balanced / attack / defense / speed"),
        Entry(keys: "O", action: "Reactor overload on / off"),
        Entry(keys: "Scroll / pinch, + / −", action: "Zoom the plot"),
        Entry(keys: "Drag / two-finger swipe", action: "Pan the plot (Z to re-centre)"),
        Entry(keys: "Y", action: "Show weapon arcs"),
        Entry(keys: "P  ·  [ / ]", action: "Pause  ·  slower / faster time"),
        Entry(keys: "Esc  ·  ?", action: "Menu  ·  this help")
    ]

    var body: some View {
        HStack(alignment: .top, spacing: 22) {
            column("HELM", KeyReference.helm)
            column("TACTICAL & SCIENCE", KeyReference.tactical)
            column("SHIP & VIEW", KeyReference.ship)
        }
    }

    func column(_ title: String, _ entries: [Entry]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(Theme.mono(10, .bold))
                .tracking(1.5)
                .foregroundColor(Theme.accent)
            ForEach(entries) { e in
                VStack(alignment: .leading, spacing: 1) {
                    Text(e.keys)
                        .font(Theme.mono(10.5, .semibold))
                        .foregroundColor(Theme.amber)
                    Text(e.action)
                        .font(Theme.mono(10))
                        .foregroundColor(Theme.text)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
