# Starbridge

A starship tactical combat simulator for macOS. You command a warship from its bridge in real time (pause whenever you like): steer to keep a fresh shield toward the enemy, juggle reactor power between engines, weapons, shields and sensors, scan targets and aim for their subsystems, send repair crews where they're needed, hail the enemy to demand surrender, and jump out when a fight turns against you.

The setting is original. The Meridian Compact, the Kharsk Hegemony, the Veyl Ascendancy, the Drift Corsairs, every ship class, ship name, weapon and line of dialogue are invented for this game. All art is drawn in code and all sound is synthesized at launch, so there are no asset files.

## Building

Requires macOS 13 or later and Xcode 15 or later, or just the Command Line Tools (`xcode-select --install`).

```sh
./build-app.sh          # release build → build/Starbridge.app
open build/Starbridge.app
```

`./build-app.sh debug` makes a debug build. You can also open the folder in Xcode (File ▸ Open… and choose `Package.swift`) and run the **Starbridge** scheme.

## Playing

From the title screen choose **Campaign** (seven missions with briefings) or **Skirmish** (pick your ship, the opposition, numbers, allies, battlefield and a seed). **How to Play** explains the rules; press **?** during a battle for the key map.

The bridge has a tactical plot in the middle and stations around it:

| Station | What it does |
|---|---|
| Helm | Heading, throttle, pursue/orbit autopilot, evasive pattern, jump drive |
| Engineering | Four power channels (0–8 pips each), presets, reactor overload and heat |
| Shields | Four facings; reinforce one to strengthen it at the others' expense |
| Science · Target | Range, bearing, which of their shields faces you, scans, sensor sweeps |
| Tactical | Weapon status and arcs, beams, torpedoes and spreads, subsystem aiming |
| Contacts | Everything on sensors, nearest first; click to target |
| Damage Control | Hull, crew, every system's health; click a system to prioritize repairs |
| Bridge Log | Reports from your officers and transmissions from other ships |

### Keyboard

| Keys | Action |
|---|---|
| A / D or ← / → | Turn (hold) |
| W / S or ↑ / ↓ | Throttle ±10% (Shift-W full ahead, X all stop) |
| Click / right-click on the plot | Target a ship / steer toward a point |
| Q · R · E | Pursue target · orbit target (again to reverse) · evasive |
| J | Charge jump drive; again to jump out |
| T · Tab | Target nearest hostile · cycle targets |
| F · G | Fire beams · beam auto-fire on/off |
| Space · Shift-Space | Torpedo · torpedo spread |
| C · V · B · H | Scan · cycle subsystem to aim at · sensor sweep · hail |
| 1–4 · 5 | Reinforce fore/port/starboard/aft shields · balance |
| 6–9 · O | Power presets (balanced/attack/defense/speed) · overload |
| Scroll/pinch · drag · Z | Zoom · pan · follow your ship again |
| Y | Show weapon arcs |
| P · [ ] · Esc · ? | Pause · time ½×/1×/2× · menu · help |

### Rules in brief

- **Shields have four facings.** Damage hits the facing toward the attacker. A facing starts recharging two seconds after its last hit, so turning a fresh shield toward the enemy is the heart of the game. A facing below 20% lets some damage bleed through.
- **Power.** 16 pips at full reactor health. Four pips in a channel is normal output, eight is double. Weapons pips set recharge and reload speed; shields pips set regeneration; engines pips set speed and turning; systems pips drive sensors, scans, accuracy and repairs. Overload adds 25% everywhere but heats the reactor; at 100% heat it trips and damages the core.
- **Damage.** Hull hits damage systems on that side of the ship (aft hits find engines, and so on) and kill crew, which slows repairs. Systems below 20% are offline. A reactor at 0% starts a core breach: repair it above 15% or eject the core, or the ship explodes and damages everything nearby.
- **Sensors.** You only see what your side's sensors can see. Nebulae halve sensor range, hide ships beyond 520 units and slow shield recharge. Veyl ships hide under shrouds and must drop them to fire; a sensor sweep reveals hidden ships for six seconds.
- **Factions fight differently.** Kharsk make prow-first attack runs behind heavy fore shields and may ram when crippled. The Veyl ambush from astern. Corsairs harass with missiles from long range and often surrender. Your escorts hold beam range and rotate their shields.

## Campaign

1. **Shakedown** — gunnery practice on the Halvard Range, until it isn't.
2. **Border Incident** — two Kharsk raiders in an asteroid field.
3. **Convoy Run** — get at least two of three freighters to the jump beacon.
4. **Shadows in the Shoal** — hunt shrouded Veyl ships inside a nebula.
5. **Last Light** — hold Outpost Vigil against three Kharsk waves until relief arrives.
6. **Calder's Reach** — command a battlecruiser and two escorts against a mixed Kharsk–Veyl force.
7. **The Iron Tyrant** — bring down a Kharsk dreadnought.

Your best rating on each mission (one to four stars) is remembered.

## Ships

| Faction | Class | Role | Notes |
|---|---|---|---|
| Meridian Compact | Kite | Frigate | Fast; fore/aft arrays, one torpedo tube |
| | Sentinel | Cruiser | Arrays on every side, torpedoes fore and aft |
| | Bastion | Battlecruiser | Heavy arrays, three-tube bow launcher, slow to turn |
| Kharsk Hegemony | Jackal | Raider | Twin forward pulse cannons, thin stern |
| | Maul | Destroyer | Pulse cannons, turret, siege torpedo |
| | Tyrant | Dreadnought | Massive forward battery, weak flanks and stern |
| Veyl Ascendancy | Shade | Stalker | Shroud, ion lance |
| | Specter | Cruiser | Shroud, twin ion lances, broadside needle beams |
| Drift Corsairs | Cutter | Raider | Beam emitter, missile swarm |
| | Brigand | Gunship | Two missile racks, broadside emitters |

## Project layout

```
Sources/Starbridge/
  Core/          Platform-independent simulation (Swift + Foundation only)
    Math.swift         Vectors, angles, intercept math, seeded random numbers
    Catalog.swift      Factions, weapons and ship classes — tune the game here
    Ship.swift         Runtime ship state: systems, power, shields, weapons
    World.swift        Projectiles, terrain, effects, log entries, outcomes
    Simulation.swift   The fixed-step world update, sensors, repairs, movement
    Combat.swift       Firing, projectiles, damage, destruction, collisions
    AI.swift           Faction doctrines for computer captains
    Commands.swift     Player orders and communications
    Scenarios.swift    Campaign missions and the skirmish generator
    Synth.swift        Sound effect synthesis
  App/           macOS front end (SwiftUI, AppKit, AVFoundation)
    StarbridgeApp.swift  App entry, settings keys, screen navigation
    GameController.swift Game loop, camera, keyboard and mouse input
    Renderer.swift       Tactical plot drawing (SwiftUI Canvas)
    ShipArt.swift        Vector hull silhouettes and faction colors
    BattleView.swift     Bridge layout, overlays, key reference
    Panels.swift         The bridge stations
    MenuViews.swift      Title, campaign, skirmish, settings, primer, debrief
    SoundEngine.swift    AVAudioEngine playback and voice callouts
    Theme.swift          Colors, fonts and console components
Resources/       Info.plist and the app icon
build-app.sh     Builds and signs Starbridge.app
```

The simulation runs at a fixed 60 steps per second and never touches the UI; the front end reads its state each frame and sends orders through `Simulation.perform(_:)`. Battles are deterministic for a given seed, so a skirmish seed always produces the same opening.

To add a ship, add a `ShipClass` in `Catalog.swift` (and a silhouette in `ShipArt.swift`). To add a mission, subclass `ScenarioScriptBase` in `Scenarios.swift` and list it in `ScenarioLibrary.campaign`.

## Settings

Master volume, bridge ambience, spoken officer callouts (off by default; they use the system voice), screen shake, full particle effects, and the default difficulty (Ensign, Commander, Admiral).

## License

MIT. See [LICENSE](LICENSE).
