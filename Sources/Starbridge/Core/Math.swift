// Math.swift — vectors, angles and a seeded random source.
//
// Everything under Core/ is plain Swift + Foundation so the simulation can be
// compiled and tested on any platform. World space uses screen orientation:
// +x is east, +y is south, and angles increase clockwise. A heading of 0
// points east; +90° points "down" the screen, which is a ship's starboard side.

import Foundation

struct Vec2: Equatable {
    var x: Double
    var y: Double

    init(_ x: Double, _ y: Double) {
        self.x = x
        self.y = y
    }

    static let zero = Vec2(0, 0)

    static func + (a: Vec2, b: Vec2) -> Vec2 { Vec2(a.x + b.x, a.y + b.y) }
    static func - (a: Vec2, b: Vec2) -> Vec2 { Vec2(a.x - b.x, a.y - b.y) }
    static func * (a: Vec2, s: Double) -> Vec2 { Vec2(a.x * s, a.y * s) }
    static func * (s: Double, a: Vec2) -> Vec2 { Vec2(a.x * s, a.y * s) }
    static func / (a: Vec2, s: Double) -> Vec2 { Vec2(a.x / s, a.y / s) }
    static prefix func - (a: Vec2) -> Vec2 { Vec2(-a.x, -a.y) }
    static func += (a: inout Vec2, b: Vec2) { a = a + b }
    static func -= (a: inout Vec2, b: Vec2) { a = a - b }
    static func *= (a: inout Vec2, s: Double) { a = a * s }

    var length: Double { (x * x + y * y).squareRoot() }
    var lengthSquared: Double { x * x + y * y }

    var normalized: Vec2 {
        let l = length
        return l > 1e-9 ? Vec2(x / l, y / l) : Vec2.zero
    }

    /// Direction of the vector in radians (atan2), clockwise from east.
    var angle: Double { atan2(y, x) }

    func dot(_ o: Vec2) -> Double { x * o.x + y * o.y }
    func cross(_ o: Vec2) -> Double { x * o.y - y * o.x }
    func distance(to o: Vec2) -> Double { (self - o).length }

    func rotated(by a: Double) -> Vec2 {
        let c = cos(a)
        let s = sin(a)
        return Vec2(x * c - y * s, x * s + y * c)
    }

    static func polar(_ angle: Double, _ radius: Double = 1) -> Vec2 {
        Vec2(cos(angle) * radius, sin(angle) * radius)
    }
}

func clamp(_ v: Double, _ lo: Double, _ hi: Double) -> Double {
    min(max(v, lo), hi)
}

func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double {
    a + (b - a) * t
}

/// Wraps an angle into [-π, π).
func wrapAngle(_ a: Double) -> Double {
    var r = fmod(a + .pi, 2 * .pi)
    if r < 0 { r += 2 * .pi }
    return r - .pi
}

func deg(_ d: Double) -> Double { d * .pi / 180 }
func toDegrees(_ r: Double) -> Double { r * 180 / .pi }

/// Compass bearing 0–359 where 000 is "up" the screen, increasing clockwise.
func compassBearing(_ angle: Double) -> Int {
    guard angle.isFinite else { return 0 }
    var d = Int(toDegrees(angle).rounded()) + 90
    d %= 360
    if d < 0 { d += 360 }
    return d
}

/// Moves `current` toward `target` by at most `maxDelta`.
func approach(_ current: Double, _ target: Double, _ maxDelta: Double) -> Double {
    if current < target { return min(current + maxDelta, target) }
    return max(current - maxDelta, target)
}

/// True if the segment a→b passes within `radius` of `center`.
func segmentIntersectsCircle(_ a: Vec2, _ b: Vec2, center c: Vec2, radius r: Double) -> Bool {
    let ab = b - a
    let len2 = ab.lengthSquared
    if len2 < 1e-9 { return a.distance(to: c) <= r }
    let t = clamp((c - a).dot(ab) / len2, 0, 1)
    let p = a + ab * t
    return p.distance(to: c) <= r
}

/// Point to aim at so a projectile of speed `s` fired from `p` meets a target
/// at `q` moving with velocity `v`. Falls back to the target's position.
func interceptPoint(shooter p: Vec2, target q: Vec2, targetVelocity v: Vec2, projectileSpeed s: Double) -> Vec2 {
    let d = q - p
    let a = v.dot(v) - s * s
    let b = 2 * d.dot(v)
    let c = d.dot(d)
    var t: Double
    if abs(a) < 1e-6 {
        t = abs(b) > 1e-9 ? -c / b : 0
    } else {
        let disc = b * b - 4 * a * c
        if disc < 0 { return q }
        let sq = disc.squareRoot()
        let t1 = (-b - sq) / (2 * a)
        let t2 = (-b + sq) / (2 * a)
        t = min(t1, t2)
        if t < 0 { t = max(t1, t2) }
    }
    if t < 0 || !t.isFinite || t > 30 { return q }
    return q + v * t
}

// MARK: - Seeded randomness

struct SplitMix64: RandomNumberGenerator {
    var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state = state &+ 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// Deterministic dice for the simulation, so a battle can be replayed from its seed.
final class Dice {
    private var gen: SplitMix64

    init(seed: UInt64) {
        gen = SplitMix64(seed: seed)
    }

    /// Uniform in [0, 1).
    func unit() -> Double {
        Double(gen.next() >> 11) * (1.0 / 9_007_199_254_740_992.0)
    }

    func range(_ a: Double, _ b: Double) -> Double {
        a + (b - a) * unit()
    }

    func chance(_ p: Double) -> Bool {
        unit() < p
    }

    /// Uniform integer in 0..<n.
    func int(_ n: Int) -> Int {
        if n <= 1 { return 0 }
        return Int(gen.next() % UInt64(n))
    }

    func sign() -> Double {
        unit() < 0.5 ? -1 : 1
    }

    func angle() -> Double {
        range(-.pi, .pi)
    }

    /// Picks an element; the array must not be empty.
    func pick<T>(_ items: [T]) -> T {
        items[int(items.count)]
    }
}

/// Zero-pads a non-negative integer to three digits ("7" → "007").
func pad3(_ n: Int) -> String {
    let s = String(n)
    return String(repeating: "0", count: max(0, 3 - s.count)) + s
}
