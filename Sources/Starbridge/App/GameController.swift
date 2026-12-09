// GameController.swift — runs the simulation clock, owns the camera, turns
// keyboard and mouse input into orders, and routes sounds and voice callouts.

import SwiftUI
import AppKit

struct Camera {
    var center = Vec2.zero
    var zoom: Double = 0.5
    var targetZoom: Double = 0.5
    var follow = true
}

struct BattleResult {
    let info: ScenarioInfo
    let difficulty: Difficulty
    let outcome: Outcome
    let rating: String
    let ratingLevel: Int          // 0…3 for victories, -1 otherwise
    let duration: Double
    let shipName: String
    let shipClass: String
    let hullFraction: Double
    let crewLost: Int
    let crewTotal: Int
    let stats: ShipStats
    let counters: BattleCounters
    let skirmish: SkirmishConfig?
}

final class GameController: ObservableObject {
    let sim: Simulation
    let info: ScenarioInfo
    let difficulty: Difficulty
    let skirmish: SkirmishConfig?
    let sound: SoundEngine
    var onFinish: ((BattleResult) -> Void)?
    var onAbort: (() -> Void)?

    @Published var hudTick = 0
    @Published var paused = false
    @Published var showPauseMenu = false
    @Published var showHelp = false
    @Published var timeScale: Double = 1
    @Published var showArcs = false

    var camera = Camera()
    var viewSize = CGSize(width: 900, height: 700)
    var hover: CGPoint? = nil
    var voiceEnabled = false
    var shakeEnabled = true
    var highEffects = true

    private var timer: Timer?
    private var lastTick: TimeInterval = 0
    private var accumulator: Double = 0
    private var hudAccumulator: Double = 0
    private var keyMonitor: Any?
    private var resignObserver: NSObjectProtocol?
    private var turnLeftHeld = false
    private var turnRightHeld = false
    private var finished = false
    private var ambientWanted = true
    private var lastContact = false
    private var lastAlertTime: Double = -100

    let timeScales: [Double] = [0.5, 1, 2]

    init(info: ScenarioInfo, difficulty: Difficulty, sound: SoundEngine, skirmish: SkirmishConfig?) {
        self.info = info
        self.difficulty = difficulty
        self.sound = sound
        self.skirmish = skirmish
        let seed = skirmish?.seed ?? (UInt64(Date().timeIntervalSince1970 * 1000) & 0xFFFF_FFFF)
        self.sim = Simulation(info: info, difficulty: difficulty, seed: seed)
        let d = UserDefaults.standard
        voiceEnabled = d.bool(forKey: SettingsKey.voice)
        shakeEnabled = d.bool(forKey: SettingsKey.shake)
        highEffects = d.bool(forKey: SettingsKey.highEffects)
        ambientWanted = d.bool(forKey: SettingsKey.ambient)
        showArcs = d.bool(forKey: SettingsKey.showArcs)
        if let p = sim.player {
            camera.center = p.position
        }
    }

    // MARK: - Lifecycle

    func start() {
        lastTick = ProcessInfo.processInfo.systemUptime
        let t = Timer(timeInterval: 1.0 / 120.0, repeats: true) { [weak self] _ in
            self?.tick()
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        installInput()
        if ambientWanted { sound.startAmbient() }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        removeInput()
        sound.stopAmbient()
        sound.stopSpeech()
    }

    var isRunning: Bool { !paused && !showPauseMenu && !showHelp }

    func tick() {
        let now = ProcessInfo.processInfo.systemUptime
        var dt = now - lastTick
        lastTick = now
        if dt > 0.1 { dt = 0.1 }
        if dt < 0 { dt = 0 }
        if isRunning {
            accumulator += dt * timeScale
            let step = 1.0 / 60.0
            var n = 0
            while accumulator >= step && n < 10 {
                sim.step(step)
                accumulator -= step
                n += 1
            }
            if n >= 10 { accumulator = 0 }
        }
        updateCamera(dt)
        drainOutputs()
        hudAccumulator += dt
        if hudAccumulator >= 0.1 {
            hudAccumulator = 0
            hudTick &+= 1
        }
        checkFinish()
    }

    func updateCamera(_ dt: Double) {
        if camera.follow, let p = sim.player, p.isActive {
            let target = p.position + p.velocity * 0.6
            let k = min(1, dt * 3.5)
            camera.center = camera.center + (target - camera.center) * k
        }
        camera.zoom += (camera.targetZoom - camera.zoom) * min(1, dt * 8)
    }

    func drainOutputs() {
        if !sim.sounds.isEmpty {
            var counts: [SoundCue: Int] = [:]
            for e in sim.sounds {
                let n = counts[e.cue, default: 0]
                if n >= 2 { continue }
                counts[e.cue] = n + 1
                var gain = e.gain
                var pan = 0.0
                if let p = e.position {
                    let rel = p - camera.center
                    gain *= clamp(1.25 - rel.length / 2600, 0.12, 1)
                    pan = clamp(rel.x / 1000, -0.8, 0.8)
                }
                sound.play(e.cue, gain: Float(gain), pan: Float(pan))
            }
            sim.sounds.removeAll()
        }
        if !sim.callouts.isEmpty {
            if voiceEnabled, let last = sim.callouts.last {
                sound.speak(last)
            }
            sim.callouts.removeAll()
        }
        let contact = sim.enemiesInContact
        if contact && !lastContact && sim.time - lastAlertTime > 25 && sim.outcome == nil {
            sound.play(.redAlert, gain: 0.75, pan: 0)
            lastAlertTime = sim.time
        }
        lastContact = contact
    }

    func checkFinish() {
        guard !finished, let o = sim.outcome else { return }
        if sim.time - sim.outcomeTime > 3.5 {
            finished = true
            onFinish?(makeResult(o))
        }
    }

    func makeResult(_ o: Outcome) -> BattleResult {
        let p = sim.player
        let hull = p?.hullFraction ?? 0
        var level = -1
        var rating = ""
        switch o.kind {
        case .victory:
            let lost = sim.counters.alliesLost
            if hull > 0.7 && lost == 0 {
                level = 3
                rating = "Meridian Star — exemplary command"
            } else if hull > 0.4 && lost <= 1 {
                level = 2
                rating = "Fleet Commendation"
            } else if hull > 0.15 {
                level = 1
                rating = "Mission Accomplished"
            } else {
                level = 0
                rating = "Pyrrhic Victory"
            }
        case .defeat:
            rating = "Board of Inquiry"
        case .withdrawal:
            rating = "Tactical Withdrawal"
        }
        let crewTotal = p?.cls.crew ?? 0
        return BattleResult(info: info, difficulty: difficulty, outcome: o, rating: rating, ratingLevel: level,
                            duration: sim.outcomeTime, shipName: p?.name ?? "—", shipClass: p?.cls.displayName ?? "",
                            hullFraction: hull, crewLost: crewTotal - (p?.crew ?? 0), crewTotal: crewTotal,
                            stats: p?.stats ?? ShipStats(), counters: sim.counters, skirmish: skirmish)
    }

    // MARK: - Commands

    func perform(_ cmd: PlayerCommand) {
        sim.perform(cmd)
        hudTick &+= 1
    }

    /// For on-screen buttons: same as perform, with a click.
    func press(_ cmd: PlayerCommand) {
        sound.play(.ui, gain: 0.5, pan: 0)
        perform(cmd)
    }

    func togglePause() {
        paused.toggle()
        hudTick &+= 1
    }

    func changeTimeScale(_ delta: Int) {
        let idx = timeScales.firstIndex(of: timeScale) ?? 1
        timeScale = timeScales[max(0, min(timeScales.count - 1, idx + delta))]
    }

    func setVoice(_ on: Bool) {
        voiceEnabled = on
        UserDefaults.standard.set(on, forKey: SettingsKey.voice)
        if !on { sound.stopSpeech() }
    }

    func abort() {
        onAbort?()
    }

    // MARK: - Camera

    func screenToWorld(_ p: CGPoint) -> Vec2 {
        Vec2(camera.center.x + (Double(p.x) - Double(viewSize.width) / 2) / camera.zoom,
             camera.center.y + (Double(p.y) - Double(viewSize.height) / 2) / camera.zoom)
    }

    func worldToScreen(_ w: Vec2) -> CGPoint {
        CGPoint(x: (w.x - camera.center.x) * camera.zoom + Double(viewSize.width) / 2,
                y: (w.y - camera.center.y) * camera.zoom + Double(viewSize.height) / 2)
    }

    var shipBoost: Double { max(1, 0.75 / camera.zoom) }

    func shipNear(_ p: CGPoint) -> Ship? {
        var best: Ship? = nil
        var bestD = Double.infinity
        for s in sim.ships where s.isActive && (s.team == .allied || sim.canSee(.allied, s)) {
            let sp = worldToScreen(s.position)
            let d = hypot(Double(sp.x - p.x), Double(sp.y - p.y))
            let r = max(18, s.radius * camera.zoom * shipBoost + 8)
            if d < r && d < bestD {
                best = s
                bestD = d
            }
        }
        return best
    }

    func zoom(by factor: Double, around p: CGPoint?) {
        let newZoom = clamp(camera.targetZoom * factor, 0.22, 3.0)
        if let p = p, !camera.follow {
            let before = screenToWorld(p)
            camera.zoom = newZoom
            camera.targetZoom = newZoom
            let after = screenToWorld(p)
            camera.center = camera.center + (before - after)
        } else {
            camera.targetZoom = newZoom
        }
    }

    func recenter() {
        camera.follow = true
    }

    // MARK: - Mouse

    func handleClick(_ p: CGPoint, alternate: Bool) {
        if showPauseMenu || showHelp { return }
        guard sim.player?.isActive == true else { return }
        if !alternate, let s = shipNear(p) {
            if !s.isPlayer {
                perform(.selectTarget(s.id))
                sound.play(.ui, gain: 0.5, pan: 0)
            }
            return
        }
        perform(.setCourse(screenToWorld(p)))
    }

    func handleScroll(dx: CGFloat, dy: CGFloat, precise: Bool, at p: CGPoint) {
        if precise {
            camera.follow = false
            camera.center = camera.center - Vec2(Double(dx), Double(dy)) / camera.zoom
        } else if dy != 0 {
            zoom(by: dy > 0 ? 1.15 : 1 / 1.15, around: p)
        }
    }

    func handleMagnify(_ m: CGFloat, at p: CGPoint) {
        zoom(by: 1 + Double(m), around: p)
    }

    func handleDrag(dx: CGFloat, dy: CGFloat) {
        camera.follow = false
        camera.center = camera.center - Vec2(Double(dx), Double(dy)) / camera.zoom
    }

    // MARK: - Keyboard

    func installInput() {
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { [weak self] event in
            guard let self = self else { return event }
            return self.handleKey(event) ? nil : event
        }
        resignObserver = NotificationCenter.default.addObserver(forName: NSApplication.didResignActiveNotification,
                                                                object: nil, queue: .main) { [weak self] _ in
            guard let self = self else { return }
            self.releaseHeldKeys()
            if self.sim.outcome == nil {
                self.showPauseMenu = true
            }
        }
    }

    func removeInput() {
        if let m = keyMonitor {
            NSEvent.removeMonitor(m)
            keyMonitor = nil
        }
        if let o = resignObserver {
            NotificationCenter.default.removeObserver(o)
            resignObserver = nil
        }
    }

    func releaseHeldKeys() {
        turnLeftHeld = false
        turnRightHeld = false
        applyTurn()
    }

    func applyTurn() {
        let v = (turnRightHeld ? 1.0 : 0.0) - (turnLeftHeld ? 1.0 : 0.0)
        sim.perform(.setTurn(v))
    }

    /// Returns true when the key was used (and should not reach the rest of the app).
    func handleKey(_ e: NSEvent) -> Bool {
        let flags = e.modifierFlags
        if flags.contains(.command) || flags.contains(.control) { return false }
        let down = e.type == .keyDown
        let shift = flags.contains(.shift)
        let code = e.keyCode
        let chars = (e.charactersIgnoringModifiers ?? "").lowercased()

        // Turning is held, so it needs key-up events too.
        if code == 123 || chars == "a" {
            turnLeftHeld = down && !showPauseMenu && !showHelp
            applyTurn()
            return true
        }
        if code == 124 || chars == "d" {
            turnRightHeld = down && !showPauseMenu && !showHelp
            applyTurn()
            return true
        }
        guard down else { return false }

        let repeatableKeys: Set<String> = ["w", "s", "=", "-", "+"]
        let repeatable = repeatableKeys.contains(chars) || code == 125 || code == 126
        if e.isARepeat && !repeatable { return true }

        if showPauseMenu || showHelp {
            if code == 53 || chars == "p" {
                if showHelp { showHelp = false } else { showPauseMenu = false }
            } else if chars == "?" || chars == "/" || code == 122 {
                showHelp.toggle()
            }
            return true
        }

        switch code {
        case 126:
            perform(.adjustThrottle(0.1))
            return true
        case 125:
            perform(.adjustThrottle(-0.1))
            return true
        case 49:
            perform(shift ? .fireTorpedoSpread : .fireTorpedo)
            return true
        case 48:
            perform(.cycleTarget(forward: !shift))
            return true
        case 53:
            showPauseMenu = true
            return true
        case 122:
            showHelp = true
            return true
        default:
            break
        }

        switch chars {
        case "w": perform(shift ? .fullAhead : .adjustThrottle(0.1))
        case "s": perform(.adjustThrottle(-0.1))
        case "x": perform(.allStop)
        case "q": perform(.pursue)
        case "r": perform(.orbit)
        case "e": perform(.toggleEvasive)
        case "j": perform(.jump)
        case "f": perform(.fireBeams)
        case "g": perform(.toggleAutoFire)
        case "t": perform(.targetNearest)
        case "v": perform(.cycleSubsystem)
        case "1": perform(.reinforce(.fore))
        case "2": perform(.reinforce(.port))
        case "3": perform(.reinforce(.starboard))
        case "4": perform(.reinforce(.aft))
        case "5", "`": perform(.reinforce(nil))
        case "6": perform(.preset(.balanced))
        case "7": perform(.preset(.attack))
        case "8": perform(.preset(.defense))
        case "9": perform(.preset(.speed))
        case "o": perform(.toggleOverload)
        case "c": perform(.scan)
        case "b": perform(.sensorSweep)
        case "h": perform(.hail)
        case "y":
            showArcs.toggle()
            UserDefaults.standard.set(showArcs, forKey: SettingsKey.showArcs)
        case "z": recenter()
        case "=", "+": zoom(by: 1.2, around: nil)
        case "-", "_": zoom(by: 1 / 1.2, around: nil)
        case "p": togglePause()
        case "[": changeTimeScale(-1)
        case "]": changeTimeScale(1)
        case "?", "/": showHelp = true
        default: return false
        }
        return true
    }
}

// MARK: - Mouse capture layer over the tactical plot

final class TacticalInputView: NSView {
    weak var game: GameController?
    private var downPoint: CGPoint? = nil
    private var lastPoint: CGPoint = .zero
    private var dragging = false
    private var alternateClick = false
    private var tracking: NSTrackingArea?

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let t = tracking { removeTrackingArea(t) }
        let t = NSTrackingArea(rect: bounds,
                               options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
                               owner: self, userInfo: nil)
        addTrackingArea(t)
        tracking = t
    }

    private func location(_ e: NSEvent) -> CGPoint {
        convert(e.locationInWindow, from: nil)
    }

    private func begin(_ e: NSEvent, alternate: Bool) {
        let p = location(e)
        downPoint = p
        lastPoint = p
        dragging = false
        alternateClick = alternate || e.modifierFlags.contains(.control) || e.modifierFlags.contains(.option)
    }

    private func drag(_ e: NSEvent) {
        let p = location(e)
        if let d = downPoint, !dragging, hypot(Double(p.x - d.x), Double(p.y - d.y)) > 5 {
            dragging = true
        }
        if dragging {
            game?.handleDrag(dx: p.x - lastPoint.x, dy: p.y - lastPoint.y)
        }
        lastPoint = p
    }

    private func end() {
        if !dragging, let d = downPoint {
            game?.handleClick(d, alternate: alternateClick)
        }
        downPoint = nil
        dragging = false
    }

    override func mouseDown(with e: NSEvent) { begin(e, alternate: false) }
    override func mouseDragged(with e: NSEvent) { drag(e) }
    override func mouseUp(with e: NSEvent) { end() }
    override func rightMouseDown(with e: NSEvent) { begin(e, alternate: true) }
    override func rightMouseDragged(with e: NSEvent) { drag(e) }
    override func rightMouseUp(with e: NSEvent) { end() }

    override func scrollWheel(with e: NSEvent) {
        game?.handleScroll(dx: e.scrollingDeltaX, dy: e.scrollingDeltaY, precise: e.hasPreciseScrollingDeltas, at: location(e))
    }

    override func magnify(with e: NSEvent) {
        game?.handleMagnify(e.magnification, at: location(e))
    }

    override func mouseMoved(with e: NSEvent) {
        game?.hover = location(e)
    }

    override func mouseExited(with e: NSEvent) {
        game?.hover = nil
    }
}

struct TacticalInputLayer: NSViewRepresentable {
    let game: GameController

    func makeNSView(context: Context) -> TacticalInputView {
        let v = TacticalInputView()
        v.game = game
        return v
    }

    func updateNSView(_ nsView: TacticalInputView, context: Context) {
        nsView.game = game
    }
}
