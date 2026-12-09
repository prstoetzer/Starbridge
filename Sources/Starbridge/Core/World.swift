// World.swift — projectiles, terrain, visual effects, the bridge log and
// other supporting types for the simulation.

import Foundation

struct Projectile {
    var id: Int
    var visual: WeaponVisual
    var kind: WeaponKind
    var ownerID: ShipID
    var team: Team
    var position: Vec2
    var velocity: Vec2
    var targetID: ShipID?
    var damage: Double
    var shieldFactor: Double
    var hullFactor: Double
    var turnRate: Double
    var speed: Double
    var life: Double
    var age: Double = 0
    var subsystem: SubsystemTarget = .hull
    var alive = true
}

struct Asteroid {
    var position: Vec2
    var radius: Double
    var rotation: Double
    var spin: Double
    var velocity: Vec2
    var shape: [Double]          // radial multipliers, one per vertex
}

struct NebulaPuff {
    var offset: Vec2
    var radius: Double
    var alpha: Double
}

struct Nebula {
    var center: Vec2
    var radius: Double
    var hue: Int                 // 0 teal, 1 violet, 2 amber
    var puffs: [NebulaPuff]
}

enum MarkerKind {
    case jumpBeacon, waypoint
}

struct Marker {
    var kind: MarkerKind
    var position: Vec2
    var radius: Double
    var label: String
}

/// A core ejected from a doomed reactor; it detonates a few seconds later.
struct EjectedCore {
    var position: Vec2
    var velocity: Vec2
    var timer: Double
    var blast: Double
}

// MARK: - Visual effects

enum EffectKind {
    case beam, explosion, shockwave, jumpFlash, shroudRipple, torpedoBurst, sweepRing, flash
}

struct Effect {
    var kind: EffectKind
    var position: Vec2
    var end: Vec2 = .zero
    var shipID: ShipID? = nil        // beams: start follows this ship
    var targetID: ShipID? = nil      // beams: end follows this ship when it hit
    var startOffset: Vec2 = .zero    // ship-space offset on the shooter
    var endOffset: Vec2 = .zero      // ship-space offset on the target
    var visual: WeaponVisual = .compactBeam
    var age: Double = 0
    var duration: Double
    var size: Double = 1
    var hit: Bool = true
    var seed: Double = 0
    var tint: Int = 0

    var progress: Double { clamp(age / max(0.001, duration), 0, 1) }
}

enum ParticleKind {
    case fire, spark, debris, smoke, plasma
}

struct Particle {
    var kind: ParticleKind
    var position: Vec2
    var velocity: Vec2
    var age: Double = 0
    var life: Double
    var size: Double
    var tint: Int = 0
    var rotation: Double = 0
    var spin: Double = 0

    var progress: Double { clamp(age / max(0.001, life), 0, 1) }
}

// MARK: - Bridge log, sound and voice cues

enum LogCategory: String {
    case helm = "HELM"
    case tactical = "TACTICAL"
    case engineering = "ENGINEERING"
    case science = "SCIENCE"
    case comms = "COMMS"
    case damage = "DAMAGE CTRL"
    case command = "COMMAND"
}

enum LogSeverity {
    case info, good, warning, critical, transmission
}

struct LogEntry: Identifiable {
    let id: Int
    let time: Double
    let category: LogCategory
    let text: String
    let severity: LogSeverity
}

enum SoundCue: CaseIterable {
    case beam, heavyBeam, lance, needle, corsairBeam, droneZap
    case pulse, torpedo, siege, missile
    case shieldHit, hullHit, explosionSmall, explosionLarge
    case scan, sweep, shroudOn, shroudOff
    case jumpCharge, jumpOut, jumpIn
    case redAlert, warning, hail, coreBreach, ui, victory, defeat
}

struct SoundEvent {
    var cue: SoundCue
    var position: Vec2?
    var gain: Double = 1
}

// MARK: - Difficulty and outcome

enum Difficulty: Int, CaseIterable {
    case ensign = 0, commander, admiral

    var label: String { ["Ensign", "Commander", "Admiral"][rawValue] }

    var summary: String {
        switch self {
        case .ensign: return "Enemies hit softer and manage power poorly."
        case .commander: return "The intended experience."
        case .admiral: return "Sharp, aggressive captains who target your systems."
        }
    }

    var enemyDamage: Double { [0.75, 1.0, 1.2][rawValue] }
    var enemyAccuracy: Double { [0.8, 1.0, 1.08][rawValue] }
    var thinkInterval: Double { [0.6, 0.35, 0.2][rawValue] }
    var smartPower: Bool { self != .ensign }
    var torpedoInterval: Double { [7.0, 4.0, 2.5][rawValue] }
}

enum OutcomeKind {
    case victory, defeat, withdrawal
}

struct Outcome {
    var kind: OutcomeKind
    var title: String
    var detail: String
}

struct BattleCounters {
    var enemiesDestroyed = 0
    var enemiesSurrendered = 0
    var enemiesFled = 0
    var alliesLost = 0
    var friendlyNames: [String] = []
}

struct PendingHail {
    var fromID: ShipID
    var toID: ShipID
    var timer: Double
}

enum DestroyCause {
    case combat, coreBreach, collision
}
