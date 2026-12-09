// StarbridgeApp.swift — application entry point and screen navigation.

import SwiftUI
import AppKit

@main
struct StarbridgeApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup("Starbridge") {
            RootView()
                .environmentObject(model)
                .frame(minWidth: 1180, minHeight: 740)
                .preferredColorScheme(.dark)
        }
        .defaultSize(width: 1440, height: 900)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandGroup(replacing: .help) {
                Button("How to Play Starbridge") {
                    model.showHowTo()
                }
            }
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSWindow.allowsAutomaticWindowTabbing = false
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}

enum SettingsKey {
    static let volume = "volume"
    static let ambient = "ambientHum"
    static let voice = "voiceCallouts"
    static let shake = "screenShake"
    static let highEffects = "highEffects"
    static let difficulty = "difficulty"
    static let showArcs = "showArcs"

    static func register() {
        UserDefaults.standard.register(defaults: [
            volume: 0.8,
            ambient: true,
            voice: false,
            shake: true,
            highEffects: true,
            difficulty: 1,
            showArcs: false
        ])
    }
}

enum Screen {
    case menu, missions, skirmish, howTo, settings, battle, debrief
}

final class AppModel: ObservableObject {
    @Published var screen: Screen = .menu
    @Published var game: GameController? = nil
    @Published var lastResult: BattleResult? = nil
    @Published var skirmish = SkirmishConfig()
    @Published var selectedMissionID: String = ScenarioLibrary.campaign[0].id
    let sound: SoundEngine
    var howToReturn: Screen = .menu

    init() {
        SettingsKey.register()
        sound = SoundEngine()
        skirmish.seed = UInt64.random(in: 1...999_999)
    }

    var difficulty: Difficulty {
        Difficulty(rawValue: UserDefaults.standard.integer(forKey: SettingsKey.difficulty)) ?? .commander
    }

    func start(_ info: ScenarioInfo, skirmish config: SkirmishConfig? = nil) {
        game?.stop()
        let g = GameController(info: info, difficulty: difficulty, sound: sound, skirmish: config)
        g.onFinish = { [weak self] result in
            self?.finish(result)
        }
        g.onAbort = { [weak self] in
            self?.abort()
        }
        game = g
        screen = .battle
        g.start()
    }

    func startSkirmish() {
        start(ScenarioLibrary.skirmish(skirmish), skirmish: skirmish)
    }

    func finish(_ result: BattleResult) {
        game?.stop()
        game = nil
        lastResult = result
        record(result)
        screen = .debrief
    }

    func abort() {
        let wasSkirmish = game?.skirmish != nil
        game?.stop()
        game = nil
        screen = wasSkirmish ? .skirmish : .missions
    }

    func retry() {
        guard let r = lastResult else { return }
        if let cfg = r.skirmish {
            start(ScenarioLibrary.skirmish(cfg), skirmish: cfg)
        } else {
            start(r.info)
        }
    }

    func restartCurrent() {
        guard let g = game else { return }
        let info = g.info
        let cfg = g.skirmish
        start(info, skirmish: cfg)
    }

    func showHowTo() {
        if screen == .battle {
            game?.showHelp = true
        } else if screen != .howTo {
            howToReturn = screen
            screen = .howTo
        }
    }

    /// Best result per mission: 0 = not completed, 1…4 = rating level + 1.
    func bestRating(_ id: String) -> Int {
        UserDefaults.standard.integer(forKey: "best." + id)
    }

    private func record(_ r: BattleResult) {
        guard r.outcome.kind == .victory, r.skirmish == nil else { return }
        let key = "best." + r.info.id
        let value = r.ratingLevel + 1
        if value > UserDefaults.standard.integer(forKey: key) {
            UserDefaults.standard.set(value, forKey: key)
        }
    }
}

struct RootView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            content
        }
    }

    @ViewBuilder
    var content: some View {
        switch model.screen {
        case .menu:
            MainMenuView()
        case .missions:
            MissionSelectView()
        case .skirmish:
            SkirmishSetupView()
        case .howTo:
            HowToPlayView()
        case .settings:
            SettingsView()
        case .debrief:
            DebriefView()
        case .battle:
            if let g = model.game {
                BattleView()
                    .environmentObject(g)
            } else {
                MainMenuView()
            }
        }
    }
}
