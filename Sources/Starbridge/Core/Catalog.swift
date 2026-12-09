// Catalog.swift — factions, weapons and ship classes.
//
// Everything here is original to Starbridge: the Meridian Compact, the Kharsk
// Hegemony, the Veyl Ascendancy and the Drift Corsairs, and all of their ships.
// Tune the game by editing the numbers in this file.

import Foundation

// MARK: - Factions

enum Faction: String, CaseIterable {
    case compact, kharsk, veyl, corsair, civilian, drone

    var displayName: String {
        switch self {
        case .compact: return "Meridian Compact"
        case .kharsk: return "Kharsk Hegemony"
        case .veyl: return "Veyl Ascendancy"
        case .corsair: return "Drift Corsairs"
        case .civilian: return "Compact Merchant Service"
        case .drone: return "Halvard Range Authority"
        }
    }

    var shortName: String {
        switch self {
        case .compact: return "Compact"
        case .kharsk: return "Kharsk"
        case .veyl: return "Veyl"
        case .corsair: return "Corsair"
        case .civilian: return "Civilian"
        case .drone: return "Drone"
        }
    }
}

// MARK: - Weapons

enum WeaponKind {
    case beam      // instant-hit energy beam
    case lance     // slow-charging heavy beam (Veyl)
    case pulse     // burst of unguided bolts
    case torpedo   // guided heavy warhead
    case missile   // swarm of small guided missiles
}

/// How a weapon looks and sounds.
enum WeaponVisual {
    case compactBeam, heavyBeam, stationBeam
    case novaTorpedo
    case kharskPulse, kharskTurret, siegeTorpedo
    case ionLance, needleBeam
    case corsairBeam, scatterMissile
    case droneZap
}

struct WeaponSpec {
    var name: String
    var kind: WeaponKind
    var visual: WeaponVisual
    var damage: Double          // per hit (per bolt for bursts)
    var range: Double           // maximum range, world units
    var optimalRange: Double    // full damage and accuracy inside this range
    var cooldown: Double        // seconds to reload one tube at nominal power
    var shieldFactor: Double = 1
    var hullFactor: Double = 1
    var accuracy: Double = 0.9
    var projectileSpeed: Double = 0
    var turnRate: Double = 0    // homing, radians per second
    var burst: Int = 1
    var burstInterval: Double = 0.1
    var beamDuration: Double = 0.45
    var tubes: Int = 1
    var ammo: Int? = nil

    var isBeam: Bool { kind == .beam || kind == .lance }
    var isLauncher: Bool { kind == .torpedo || kind == .missile }
    var projectileLife: Double { projectileSpeed > 0 ? range / projectileSpeed : 0 }
}

extension WeaponSpec {
    // Meridian Compact
    static let beamArray = WeaponSpec(name: "Beam Array", kind: .beam, visual: .compactBeam,
                                      damage: 15, range: 720, optimalRange: 380, cooldown: 3.0,
                                      accuracy: 0.92, beamDuration: 0.5)
    static let heavyBeam = WeaponSpec(name: "Heavy Beam Array", kind: .beam, visual: .heavyBeam,
                                      damage: 23, range: 780, optimalRange: 420, cooldown: 3.6,
                                      accuracy: 0.9, beamDuration: 0.6)
    static let stationBeam = WeaponSpec(name: "Defense Array", kind: .beam, visual: .stationBeam,
                                        damage: 17, range: 900, optimalRange: 520, cooldown: 2.8,
                                        accuracy: 0.94, beamDuration: 0.5)
    static let novaTorpedo = WeaponSpec(name: "Nova Torpedo", kind: .torpedo, visual: .novaTorpedo,
                                        damage: 46, range: 1650, optimalRange: 1650, cooldown: 7.0,
                                        hullFactor: 1.25, accuracy: 1.0, projectileSpeed: 290, turnRate: 1.4,
                                        tubes: 2, ammo: 16)

    // Kharsk Hegemony
    static let pulseCannon = WeaponSpec(name: "Pulse Cannon", kind: .pulse, visual: .kharskPulse,
                                        damage: 7, range: 650, optimalRange: 350, cooldown: 3.0,
                                        shieldFactor: 0.85, hullFactor: 1.25, accuracy: 0.86,
                                        projectileSpeed: 720, burst: 3, burstInterval: 0.11)
    static let heavyPulse = WeaponSpec(name: "Heavy Pulse Cannon", kind: .pulse, visual: .kharskPulse,
                                       damage: 10, range: 690, optimalRange: 380, cooldown: 3.2,
                                       shieldFactor: 0.85, hullFactor: 1.25, accuracy: 0.85,
                                       projectileSpeed: 680, burst: 3, burstInterval: 0.12)
    static let pulseTurret = WeaponSpec(name: "Pulse Turret", kind: .pulse, visual: .kharskTurret,
                                        damage: 5, range: 560, optimalRange: 300, cooldown: 2.4,
                                        shieldFactor: 0.85, hullFactor: 1.2, accuracy: 0.82,
                                        projectileSpeed: 700, burst: 2, burstInterval: 0.14)
    static let siegeTorpedo = WeaponSpec(name: "Siege Torpedo", kind: .torpedo, visual: .siegeTorpedo,
                                         damage: 68, range: 1400, optimalRange: 1400, cooldown: 12,
                                         shieldFactor: 0.9, hullFactor: 1.3, accuracy: 1.0,
                                         projectileSpeed: 220, turnRate: 1.1, tubes: 1, ammo: 6)

    // Veyl Ascendancy
    static let ionLance = WeaponSpec(name: "Ion Lance", kind: .lance, visual: .ionLance,
                                     damage: 40, range: 820, optimalRange: 520, cooldown: 6.0,
                                     shieldFactor: 1.45, hullFactor: 0.85, accuracy: 0.95, beamDuration: 0.9)
    static let needleBeam = WeaponSpec(name: "Needle Beam", kind: .beam, visual: .needleBeam,
                                       damage: 9, range: 620, optimalRange: 320, cooldown: 2.0,
                                       shieldFactor: 1.1, hullFactor: 0.9, accuracy: 0.9, beamDuration: 0.35)

    // Drift Corsairs
    static let corsairBeam = WeaponSpec(name: "Beam Emitter", kind: .beam, visual: .corsairBeam,
                                        damage: 10, range: 620, optimalRange: 320, cooldown: 2.4,
                                        accuracy: 0.85, beamDuration: 0.4)
    static let scatterMissiles = WeaponSpec(name: "Scatter Missiles", kind: .missile, visual: .scatterMissile,
                                            damage: 7, range: 1250, optimalRange: 1250, cooldown: 9,
                                            shieldFactor: 0.8, hullFactor: 1.2, accuracy: 1.0,
                                            projectileSpeed: 380, turnRate: 2.6, burst: 4, burstInterval: 0.12,
                                            tubes: 1, ammo: 10)

    // Training
    static let droneZap = WeaponSpec(name: "Training Emitter", kind: .beam, visual: .droneZap,
                                     damage: 2, range: 420, optimalRange: 250, cooldown: 3.0,
                                     accuracy: 0.6, beamDuration: 0.3)
}

// MARK: - Ship classes

enum HullStyle: Hashable {
    case kite, sentinel, bastion
    case jackal, maul, tyrant
    case shade, specter
    case cutter, brigand
    case freighter, outpost, drone
}

/// Which side of the hull a component sits on (nil means deep inside).
enum Facing: Int, CaseIterable {
    case fore = 0, starboard = 1, aft = 2, port = 3

    var name: String { ["Fore", "Starboard", "Aft", "Port"][rawValue] }
    var short: String { ["FWD", "STBD", "AFT", "PORT"][rawValue] }

    /// Centre of this facing relative to the bow, radians.
    var centerAngle: Double { Double(rawValue) * .pi / 2 }

    static func from(relativeAngle a: Double) -> Facing {
        let w = wrapAngle(a)
        if abs(w) <= .pi / 4 { return .fore }
        if abs(w) >= 3 * .pi / 4 { return .aft }
        return w > 0 ? .starboard : .port
    }
}

struct MountSpec {
    var label: String
    var weapon: WeaponSpec
    var angle: Double            // degrees from the bow, + is starboard
    var arc: Double              // total arc width, degrees
    var offset: Vec2             // position on the hull, fraction of ship length
    var location: Facing?
    var tubes: Int? = nil        // override the weapon's tube count
    var ammo: Int? = nil         // override the weapon's ammunition
}

struct ShipClass {
    var id: String
    var name: String
    var role: String
    var faction: Faction
    var style: HullStyle
    var length: Double
    var maxHull: Double
    var shields: [Double]        // fore, starboard, aft, port
    var shieldRegen: Double      // fraction of a facing's maximum per second
    var maxSpeed: Double
    var acceleration: Double
    var turnRate: Double         // degrees per second
    var crew: Int
    var repairTeams: Int
    var sensorRange: Double
    var mounts: [MountSpec]
    var hasJumpDrive: Bool = true
    var hasShroud: Bool = false
    var isStation: Bool = false
    var points: Int = 100
    var summary: String = ""

    var radius: Double { isStation ? length * 0.45 : length * 0.36 }
    var displayName: String { "\(name)-class \(role)" }
    var hasWeapons: Bool { !mounts.isEmpty }
}

enum ShipCatalog {
    // MARK: Meridian Compact

    static let kite = ShipClass(
        id: "kite", name: "Kite", role: "Frigate", faction: .compact, style: .kite,
        length: 34, maxHull: 230, shields: [110, 100, 90, 100], shieldRegen: 0.035,
        maxSpeed: 155, acceleration: 70, turnRate: 95, crew: 70, repairTeams: 2, sensorRange: 2200,
        mounts: [
            MountSpec(label: "Fore Beam Array", weapon: .beamArray, angle: 0, arc: 210, offset: Vec2(0.30, 0), location: .fore),
            MountSpec(label: "Aft Beam Array", weapon: .beamArray, angle: 180, arc: 180, offset: Vec2(-0.30, 0), location: .aft),
            MountSpec(label: "Torpedo Launcher", weapon: .novaTorpedo, angle: 0, arc: 60, offset: Vec2(0.46, 0), location: .fore, tubes: 1, ammo: 10)
        ],
        points: 100,
        summary: "Fast and nimble, with a light punch. Wins by out-turning heavier ships and keeping a fresh shield toward the enemy."
    )

    static let sentinel = ShipClass(
        id: "sentinel", name: "Sentinel", role: "Cruiser", faction: .compact, style: .sentinel,
        length: 48, maxHull: 420, shields: [170, 150, 140, 150], shieldRegen: 0.03,
        maxSpeed: 118, acceleration: 45, turnRate: 55, crew: 240, repairTeams: 3, sensorRange: 2400,
        mounts: [
            MountSpec(label: "Dorsal Beam Array", weapon: .beamArray, angle: 0, arc: 270, offset: Vec2(0.10, 0), location: .fore),
            MountSpec(label: "Port Beam Array", weapon: .beamArray, angle: -90, arc: 180, offset: Vec2(-0.10, -0.16), location: .port),
            MountSpec(label: "Starboard Beam Array", weapon: .beamArray, angle: 90, arc: 180, offset: Vec2(-0.10, 0.16), location: .starboard),
            MountSpec(label: "Fore Torpedo Launcher", weapon: .novaTorpedo, angle: 0, arc: 60, offset: Vec2(0.46, 0), location: .fore, tubes: 2, ammo: 18),
            MountSpec(label: "Aft Torpedo Launcher", weapon: .novaTorpedo, angle: 180, arc: 60, offset: Vec2(-0.46, 0), location: .aft, tubes: 1, ammo: 8)
        ],
        points: 200,
        summary: "The backbone of the Compact fleet. Beam arrays cover every side, with torpedo tubes fore and aft."
    )

    static let bastion = ShipClass(
        id: "bastion", name: "Bastion", role: "Battlecruiser", faction: .compact, style: .bastion,
        length: 64, maxHull: 640, shields: [240, 210, 190, 210], shieldRegen: 0.028,
        maxSpeed: 92, acceleration: 32, turnRate: 36, crew: 520, repairTeams: 4, sensorRange: 2600,
        mounts: [
            MountSpec(label: "Forward Heavy Array", weapon: .heavyBeam, angle: 0, arc: 180, offset: Vec2(0.30, 0), location: .fore),
            MountSpec(label: "Port Beam Array", weapon: .beamArray, angle: -90, arc: 180, offset: Vec2(0, -0.20), location: .port),
            MountSpec(label: "Starboard Beam Array", weapon: .beamArray, angle: 90, arc: 180, offset: Vec2(0, 0.20), location: .starboard),
            MountSpec(label: "Aft Heavy Array", weapon: .heavyBeam, angle: 180, arc: 200, offset: Vec2(-0.35, 0), location: .aft),
            MountSpec(label: "Fore Torpedo Launcher", weapon: .novaTorpedo, angle: 0, arc: 60, offset: Vec2(0.48, 0), location: .fore, tubes: 3, ammo: 24),
            MountSpec(label: "Aft Torpedo Launcher", weapon: .novaTorpedo, angle: 180, arc: 60, offset: Vec2(-0.48, 0), location: .aft, tubes: 1, ammo: 10)
        ],
        points: 340,
        summary: "Slow, heavily shielded and bristling with heavy arrays. Turning is its weakness — plan your approach."
    )

    // MARK: Kharsk Hegemony

    static let jackal = ShipClass(
        id: "jackal", name: "Jackal", role: "Raider", faction: .kharsk, style: .jackal,
        length: 32, maxHull: 190, shields: [130, 85, 60, 85], shieldRegen: 0.03,
        maxSpeed: 165, acceleration: 80, turnRate: 100, crew: 45, repairTeams: 1, sensorRange: 2000,
        mounts: [
            MountSpec(label: "Port Pulse Cannon", weapon: .pulseCannon, angle: -4, arc: 90, offset: Vec2(0.45, -0.12), location: .fore),
            MountSpec(label: "Starboard Pulse Cannon", weapon: .pulseCannon, angle: 4, arc: 90, offset: Vec2(0.45, 0.12), location: .fore)
        ],
        points: 90,
        summary: "Hit-and-run raider. Strong prow shield, thin aft shield, and twin forward cannons."
    )

    static let maul = ShipClass(
        id: "maul", name: "Maul", role: "Destroyer", faction: .kharsk, style: .maul,
        length: 46, maxHull: 380, shields: [200, 130, 90, 130], shieldRegen: 0.03,
        maxSpeed: 125, acceleration: 50, turnRate: 60, crew: 160, repairTeams: 2, sensorRange: 2200,
        mounts: [
            MountSpec(label: "Port Pulse Cannon", weapon: .pulseCannon, angle: -5, arc: 100, offset: Vec2(0.42, -0.20), location: .fore),
            MountSpec(label: "Starboard Pulse Cannon", weapon: .pulseCannon, angle: 5, arc: 100, offset: Vec2(0.42, 0.20), location: .fore),
            MountSpec(label: "Dorsal Pulse Turret", weapon: .pulseTurret, angle: 0, arc: 300, offset: Vec2(-0.05, 0), location: nil),
            MountSpec(label: "Siege Torpedo Tube", weapon: .siegeTorpedo, angle: 0, arc: 50, offset: Vec2(0.50, 0), location: .fore)
        ],
        points: 180,
        summary: "A brawler. Charges in prow-first behind a heavy fore shield and carries a siege torpedo."
    )

    static let tyrant = ShipClass(
        id: "tyrant", name: "Tyrant", role: "Dreadnought", faction: .kharsk, style: .tyrant,
        length: 82, maxHull: 820, shields: [300, 210, 150, 210], shieldRegen: 0.025,
        maxSpeed: 78, acceleration: 26, turnRate: 28, crew: 640, repairTeams: 4, sensorRange: 2600,
        mounts: [
            MountSpec(label: "Prow Heavy Pulse", weapon: .heavyPulse, angle: 0, arc: 80, offset: Vec2(0.50, 0), location: .fore),
            MountSpec(label: "Port Heavy Pulse", weapon: .heavyPulse, angle: -10, arc: 100, offset: Vec2(0.38, -0.22), location: .fore),
            MountSpec(label: "Starboard Heavy Pulse", weapon: .heavyPulse, angle: 10, arc: 100, offset: Vec2(0.38, 0.22), location: .fore),
            MountSpec(label: "Port Broadside Turret", weapon: .pulseTurret, angle: -90, arc: 160, offset: Vec2(-0.05, -0.28), location: .port),
            MountSpec(label: "Starboard Broadside Turret", weapon: .pulseTurret, angle: 90, arc: 160, offset: Vec2(-0.05, 0.28), location: .starboard),
            MountSpec(label: "Siege Tube A", weapon: .siegeTorpedo, angle: 0, arc: 50, offset: Vec2(0.45, -0.08), location: .fore),
            MountSpec(label: "Siege Tube B", weapon: .siegeTorpedo, angle: 0, arc: 50, offset: Vec2(0.45, 0.08), location: .fore)
        ],
        points: 420,
        summary: "A clan flagship. Enormous forward firepower; its broad flanks and stern are where it can be hurt."
    )

    // MARK: Veyl Ascendancy

    static let shade = ShipClass(
        id: "shade", name: "Shade", role: "Stalker", faction: .veyl, style: .shade,
        length: 36, maxHull: 200, shields: [110, 100, 90, 100], shieldRegen: 0.032,
        maxSpeed: 150, acceleration: 65, turnRate: 85, crew: 55, repairTeams: 1, sensorRange: 2400,
        mounts: [
            MountSpec(label: "Ion Lance", weapon: .ionLance, angle: 0, arc: 60, offset: Vec2(0.45, 0), location: .fore),
            MountSpec(label: "Needle Beam", weapon: .needleBeam, angle: 0, arc: 240, offset: Vec2(0, 0), location: nil)
        ],
        hasShroud: true,
        points: 130,
        summary: "An ambush predator. Hides under its shroud, strikes with an ion lance, and vanishes again."
    )

    static let specter = ShipClass(
        id: "specter", name: "Specter", role: "Cruiser", faction: .veyl, style: .specter,
        length: 54, maxHull: 430, shields: [160, 150, 130, 150], shieldRegen: 0.03,
        maxSpeed: 112, acceleration: 42, turnRate: 50, crew: 210, repairTeams: 3, sensorRange: 2600,
        mounts: [
            MountSpec(label: "Port Ion Lance", weapon: .ionLance, angle: -6, arc: 70, offset: Vec2(0.40, -0.25), location: .fore),
            MountSpec(label: "Starboard Ion Lance", weapon: .ionLance, angle: 6, arc: 70, offset: Vec2(0.40, 0.25), location: .fore),
            MountSpec(label: "Port Needle Beam", weapon: .needleBeam, angle: -90, arc: 180, offset: Vec2(-0.10, -0.30), location: .port),
            MountSpec(label: "Starboard Needle Beam", weapon: .needleBeam, angle: 90, arc: 180, offset: Vec2(-0.10, 0.30), location: .starboard)
        ],
        hasShroud: true,
        points: 260,
        summary: "Twin ion lances strip shields in a single pass. Shrouded, it can choose exactly where to strike."
    )

    // MARK: Drift Corsairs

    static let cutter = ShipClass(
        id: "cutter", name: "Cutter", role: "Raider", faction: .corsair, style: .cutter,
        length: 30, maxHull: 160, shields: [80, 75, 70, 75], shieldRegen: 0.03,
        maxSpeed: 170, acceleration: 85, turnRate: 105, crew: 35, repairTeams: 1, sensorRange: 2000,
        mounts: [
            MountSpec(label: "Beam Emitter", weapon: .corsairBeam, angle: 0, arc: 180, offset: Vec2(0.40, 0), location: .fore),
            MountSpec(label: "Missile Rack", weapon: .scatterMissiles, angle: 0, arc: 270, offset: Vec2(0, 0), location: nil, ammo: 8)
        ],
        points: 70,
        summary: "A patched-together raider that keeps its distance and throws missile swarms."
    )

    static let brigand = ShipClass(
        id: "brigand", name: "Brigand", role: "Gunship", faction: .corsair, style: .brigand,
        length: 42, maxHull: 320, shields: [130, 120, 100, 120], shieldRegen: 0.03,
        maxSpeed: 128, acceleration: 55, turnRate: 70, crew: 95, repairTeams: 2, sensorRange: 2200,
        mounts: [
            MountSpec(label: "Port Beam Emitter", weapon: .corsairBeam, angle: -40, arc: 180, offset: Vec2(0.25, -0.20), location: .port),
            MountSpec(label: "Starboard Beam Emitter", weapon: .corsairBeam, angle: 40, arc: 180, offset: Vec2(0.25, 0.20), location: .starboard),
            MountSpec(label: "Missile Rack A", weapon: .scatterMissiles, angle: 0, arc: 270, offset: Vec2(-0.10, -0.15), location: nil),
            MountSpec(label: "Missile Rack B", weapon: .scatterMissiles, angle: 0, arc: 270, offset: Vec2(-0.10, 0.15), location: nil)
        ],
        points: 150,
        summary: "The corsairs' heavy hitter: two missile racks and broadside emitters."
    )

    // MARK: Civil and other

    static let freighter = ShipClass(
        id: "mule", name: "Mule", role: "Freighter", faction: .civilian, style: .freighter,
        length: 52, maxHull: 280, shields: [60, 60, 60, 60], shieldRegen: 0.03,
        maxSpeed: 62, acceleration: 18, turnRate: 22, crew: 30, repairTeams: 1, sensorRange: 1800,
        mounts: [],
        points: 0,
        summary: "A slow bulk hauler with token shielding."
    )

    static let outpost = ShipClass(
        id: "outpost", name: "Vigil", role: "Outpost", faction: .compact, style: .outpost,
        length: 130, maxHull: 1500, shields: [320, 320, 320, 320], shieldRegen: 0.03,
        maxSpeed: 0, acceleration: 0, turnRate: 3, crew: 420, repairTeams: 4, sensorRange: 3000,
        mounts: [
            MountSpec(label: "Defense Array A", weapon: .stationBeam, angle: 0, arc: 150, offset: Vec2(0.40, 0), location: .fore),
            MountSpec(label: "Defense Array B", weapon: .stationBeam, angle: 60, arc: 150, offset: Vec2(0.20, 0.35), location: .starboard),
            MountSpec(label: "Defense Array C", weapon: .stationBeam, angle: 120, arc: 150, offset: Vec2(-0.20, 0.35), location: .starboard),
            MountSpec(label: "Defense Array D", weapon: .stationBeam, angle: 180, arc: 150, offset: Vec2(-0.40, 0), location: .aft),
            MountSpec(label: "Defense Array E", weapon: .stationBeam, angle: 240, arc: 150, offset: Vec2(-0.20, -0.35), location: .port),
            MountSpec(label: "Defense Array F", weapon: .stationBeam, angle: 300, arc: 150, offset: Vec2(0.20, -0.35), location: .port),
            MountSpec(label: "Torpedo Battery North", weapon: .novaTorpedo, angle: -90, arc: 200, offset: Vec2(0, -0.40), location: .port, tubes: 2, ammo: 40),
            MountSpec(label: "Torpedo Battery South", weapon: .novaTorpedo, angle: 90, arc: 200, offset: Vec2(0, 0.40), location: .starboard, tubes: 2, ammo: 40)
        ],
        hasJumpDrive: false,
        isStation: true,
        points: 0,
        summary: "A fortified frontier outpost with defense arrays on every side."
    )

    static let drone = ShipClass(
        id: "drone", name: "Range", role: "Target Drone", faction: .drone, style: .drone,
        length: 18, maxHull: 60, shields: [30, 30, 30, 30], shieldRegen: 0.02,
        maxSpeed: 70, acceleration: 40, turnRate: 80, crew: 0, repairTeams: 0, sensorRange: 1200,
        mounts: [],
        hasJumpDrive: false,
        points: 10,
        summary: "An unmanned target for gunnery practice."
    )

    static let playable: [ShipClass] = [kite, sentinel, bastion]
    static let all: [ShipClass] = [kite, sentinel, bastion, jackal, maul, tyrant, shade, specter, cutter, brigand, freighter, outpost, drone]

    static func byID(_ id: String) -> ShipClass {
        all.first { $0.id == id } ?? sentinel
    }
}

// MARK: - Names

enum ShipNames {
    static let compact = ["MCS Halcyon", "MCS Perihelion", "MCS Clarion", "MCS Tenacity", "MCS Wayfarer",
                          "MCS Bulwark", "MCS Steadfast", "MCS Ardent", "MCS Corona", "MCS Lantern"]
    static let kharsk = ["KHS Bloodfang", "KHS Ironjaw", "KHS Gravemaker", "KHS Rendclaw", "KHS Ashmaw",
                         "KHS Harrowgrim", "KHS Blackthorn", "KHS Skullsplitter", "KHS Gorehound", "KHS Emberfist"]
    static let veyl = ["Quiet Hour", "Pale Verdict", "Unseen Hand", "Patience", "Vigil of Thorns",
                       "Ninth Mercy", "Whisper of Ash", "Last Courtesy"]
    static let corsair = ["Bad Penny", "Second Chance", "Gilded Rat", "Debt Collector", "No Refunds",
                          "Rusty Promise", "Wandering Eye", "Loose Change"]
    static let freighter = ["CMV Coriel Dawn", "CMV Long Haul", "CMV Seven Sisters", "CMV Patient Ox", "CMV Harrow Bell"]

    static func pool(for faction: Faction) -> [String] {
        switch faction {
        case .compact: return compact
        case .kharsk: return kharsk
        case .veyl: return veyl
        case .corsair: return corsair
        case .civilian: return freighter
        case .drone: return ["Target Drone"]
        }
    }
}
