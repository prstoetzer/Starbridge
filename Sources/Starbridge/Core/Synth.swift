// Synth.swift — every sound in Starbridge is generated here at launch from
// simple oscillators, filtered noise and envelopes. No audio files ship with
// the game. Output is mono Float samples at 44.1 kHz.

import Foundation

enum Synth {
    static let sampleRate: Double = 44_100

    static func render(_ cue: SoundCue) -> [Float] {
        switch cue {
        case .beam: return beam(base: 880, glideTo: 820, duration: 0.55, buzz: 0.25, shimmer: 1760)
        case .heavyBeam: return beam(base: 560, glideTo: 500, duration: 0.7, buzz: 0.35, shimmer: 1120)
        case .lance: return lance()
        case .needle: return beam(base: 1500, glideTo: 1400, duration: 0.32, buzz: 0.15, shimmer: 3000)
        case .corsairBeam: return beam(base: 1100, glideTo: 950, duration: 0.42, buzz: 0.6, shimmer: 2200)
        case .droneZap: return beam(base: 2000, glideTo: 1800, duration: 0.2, buzz: 0.1, shimmer: 4000)
        case .pulse: return pulse()
        case .torpedo: return torpedo(low: 90, ping: 1250, duration: 0.85)
        case .siege: return torpedo(low: 55, ping: 700, duration: 1.1)
        case .missile: return missile()
        case .shieldHit: return shieldHit()
        case .hullHit: return hullHit()
        case .explosionSmall: return explosion(duration: 1.4, low: 55, cutoffStart: 3000, cutoffEnd: 180, seed: 11)
        case .explosionLarge: return explosion(duration: 3.0, low: 38, cutoffStart: 2200, cutoffEnd: 90, seed: 23)
        case .scan: return scan()
        case .sweep: return sweep()
        case .shroudOn: return shroud(rising: false)
        case .shroudOff: return shroud(rising: true)
        case .jumpCharge: return jumpCharge()
        case .jumpOut: return jump(reverse: false)
        case .jumpIn: return jump(reverse: true)
        case .redAlert: return klaxon()
        case .warning: return beeps(freq: 880, count: 2, length: 0.12, gap: 0.08)
        case .hail: return hailChirp()
        case .coreBreach: return alarm()
        case .ui: return click()
        case .victory: return arpeggio([523.25, 659.25, 783.99, 1046.5], noteLength: 0.17, tail: 1.3)
        case .defeat: return arpeggio([440.0, 349.23, 293.66, 220.0], noteLength: 0.26, tail: 1.5)
        }
    }

    // MARK: - Building blocks

    struct Noise {
        var state: UInt32

        init(seed: UInt32 = 0x1234_5678) {
            state = seed
        }

        /// White noise in [-1, 1).
        mutating func next() -> Double {
            state = state &* 1_664_525 &+ 1_013_904_223
            return Double(state >> 8) / 16_777_216.0 * 2 - 1
        }
    }

    struct OnePole {
        var y = 0.0

        mutating func lowpass(_ x: Double, cutoff: Double) -> Double {
            let a = 1 - exp(-2 * Double.pi * max(10, cutoff) / Synth.sampleRate)
            y += a * (x - y)
            return y
        }
    }

    static func count(_ duration: Double) -> Int {
        max(1, Int(duration * sampleRate))
    }

    static func envelope(_ t: Double, attack: Double, release: Double, duration: Double) -> Double {
        if t < attack { return t / max(attack, 1e-4) }
        if t > duration - release { return max(0, (duration - t) / max(release, 1e-4)) }
        return 1
    }

    static func normalize(_ s: inout [Float], peak: Float) {
        var m: Float = 0
        for v in s { m = max(m, abs(v)) }
        guard m > 1e-6 else { return }
        let k = peak / m
        for i in s.indices { s[i] *= k }
    }

    static func addEcho(_ s: inout [Float], delay: Double, feedback: Float, taps: Int) {
        let d = Int(delay * sampleRate)
        guard d > 0 else { return }
        let original = s
        var gain = feedback
        for k in 1...max(1, taps) {
            let offset = d * k
            if offset >= s.count { break }
            for i in offset..<s.count {
                s[i] += original[i - offset] * gain
            }
            gain *= feedback
        }
    }

    // MARK: - Weapons

    static func beam(base: Double, glideTo: Double, duration: Double, buzz: Double, shimmer: Double) -> [Float] {
        let n = count(duration)
        var out = [Float](repeating: 0, count: n)
        var p1 = 0.0
        var p2 = 0.0
        var p3 = 0.0
        var noise = Noise(seed: 77)
        var lp = OnePole()
        for i in 0..<n {
            let t = Double(i) / sampleRate
            let u = t / duration
            let f = base + (glideTo - base) * u
            let vib = 1 + 0.012 * sin(2 * .pi * 7 * t)
            p1 += 2 * .pi * f * vib / sampleRate
            p2 += 2 * .pi * f * 1.5 * vib / sampleRate
            p3 += 2 * .pi * shimmer / sampleRate
            var v = sin(p1) + 0.45 * sin(2 * p1) + buzz * sin(3 * p1) * sin(p2)
            v += 0.25 * sin(p3) * (0.5 + 0.5 * sin(2 * .pi * 31 * t))
            v += 0.12 * lp.lowpass(noise.next(), cutoff: 4000)
            out[i] = Float(v * envelope(t, attack: 0.012, release: duration * 0.45, duration: duration))
        }
        normalize(&out, peak: 0.55)
        return out
    }

    static func lance() -> [Float] {
        let duration = 0.95
        let n = count(duration)
        var out = [Float](repeating: 0, count: n)
        var p = 0.0
        var pw = 0.0
        var noise = Noise(seed: 91)
        var lp = OnePole()
        for i in 0..<n {
            let t = Double(i) / sampleRate
            let u = t / duration
            p += 2 * .pi * (240 + 120 * u) / sampleRate
            pw += 2 * .pi * (1700 + 900 * u) / sampleRate
            let ring = sin(2 * .pi * 47 * t)
            var v = (sin(p) + 0.6 * sin(2 * p + 0.3) + 0.3 * sin(3 * p)) * (0.6 + 0.4 * ring)
            v += 0.22 * sin(pw) * u
            v += 0.3 * lp.lowpass(noise.next(), cutoff: 900)
            out[i] = Float(v * envelope(t, attack: 0.03, release: 0.35, duration: duration))
        }
        normalize(&out, peak: 0.6)
        return out
    }

    static func pulse() -> [Float] {
        let duration = 0.17
        let n = count(duration)
        var out = [Float](repeating: 0, count: n)
        var p = 0.0
        var noise = Noise(seed: 5)
        for i in 0..<n {
            let t = Double(i) / sampleRate
            let f = 160 + 760 * exp(-t * 28)
            p += 2 * .pi * f / sampleRate
            var v = tanh(2.5 * sin(p)) * exp(-t * 14)
            v += noise.next() * exp(-t * 90) * 0.5
            out[i] = Float(v * envelope(t, attack: 0.002, release: 0.03, duration: duration))
        }
        normalize(&out, peak: 0.5)
        return out
    }

    static func torpedo(low: Double, ping: Double, duration: Double) -> [Float] {
        let n = count(duration)
        var out = [Float](repeating: 0, count: n)
        var pt = 0.0
        var pp = 0.0
        var noise = Noise(seed: 31)
        var lp = OnePole()
        for i in 0..<n {
            let t = Double(i) / sampleRate
            let u = t / duration
            pt += 2 * .pi * low * (1 + 0.8 * exp(-t * 20)) / sampleRate
            pp += 2 * .pi * ping * (1 - 0.35 * u) / sampleRate
            var v = sin(pt) * exp(-t * 9) * 1.2
            v += 0.45 * sin(pp) * exp(-t * 5) * (0.7 + 0.3 * sin(2 * .pi * 22 * t))
            let whoosh = lp.lowpass(noise.next(), cutoff: 400 + 2600 * u)
            v += 0.6 * whoosh * sin(.pi * u)
            out[i] = Float(v * envelope(t, attack: 0.004, release: 0.2, duration: duration))
        }
        normalize(&out, peak: 0.6)
        return out
    }

    static func missile() -> [Float] {
        let duration = 0.5
        let n = count(duration)
        var out = [Float](repeating: 0, count: n)
        var noise = Noise(seed: 13)
        var lp = OnePole()
        var hp = OnePole()
        var p = 0.0
        for i in 0..<n {
            let t = Double(i) / sampleRate
            let u = t / duration
            let x = noise.next()
            let low = lp.lowpass(x, cutoff: 1200 + 3000 * u)
            let band = low - hp.lowpass(low, cutoff: 500 + 1500 * u)
            p += 2 * .pi * (600 + 900 * u) / sampleRate
            let v = band * 1.4 + 0.15 * sin(p)
            out[i] = Float(v * envelope(t, attack: 0.02, release: 0.25, duration: duration))
        }
        normalize(&out, peak: 0.45)
        return out
    }

    // MARK: - Impacts

    static func shieldHit() -> [Float] {
        let duration = 0.5
        let n = count(duration)
        var out = [Float](repeating: 0, count: n)
        let partials: [(Double, Double, Double)] = [(523, 1.0, 6), (1307, 0.6, 9), (2213, 0.45, 12), (3001, 0.3, 15), (4111, 0.2, 20)]
        var noise = Noise(seed: 3)
        for i in 0..<n {
            let t = Double(i) / sampleRate
            let wobble = 1 + 0.02 * sin(2 * .pi * 13 * t)
            var v = 0.0
            for (f, a, d) in partials {
                v += a * sin(2 * .pi * f * wobble * t) * exp(-t * d)
            }
            v += noise.next() * exp(-t * 60) * 0.6
            out[i] = Float(v * envelope(t, attack: 0.001, release: 0.08, duration: duration))
        }
        normalize(&out, peak: 0.45)
        return out
    }

    static func hullHit() -> [Float] {
        let duration = 0.45
        let n = count(duration)
        var out = [Float](repeating: 0, count: n)
        var noise = Noise(seed: 47)
        var crackle = Noise(seed: 101)
        var lp = OnePole()
        var p = 0.0
        for i in 0..<n {
            let t = Double(i) / sampleRate
            p += 2 * .pi * (60 + 40 * exp(-t * 30)) / sampleRate
            var v = lp.lowpass(noise.next(), cutoff: 1800) * exp(-t * 10) * 2.2
            v += sin(p) * exp(-t * 12) * 0.9
            if crackle.next() > 0.985 { v += crackle.next() * exp(-t * 6) }
            out[i] = Float(v * envelope(t, attack: 0.001, release: 0.1, duration: duration))
        }
        normalize(&out, peak: 0.6)
        return out
    }

    static func explosion(duration: Double, low: Double, cutoffStart: Double, cutoffEnd: Double, seed: UInt32) -> [Float] {
        let n = count(duration)
        var out = [Float](repeating: 0, count: n)
        var noise = Noise(seed: seed)
        var crackle = Noise(seed: seed &+ 7)
        var lp = OnePole()
        var brown = 0.0
        var p = 0.0
        for i in 0..<n {
            let t = Double(i) / sampleRate
            let u = t / duration
            let cutoff = cutoffStart * pow(cutoffEnd / cutoffStart, u)
            let w = noise.next()
            brown = brown * 0.995 + w * 0.05
            var v = lp.lowpass(w, cutoff: cutoff) * 1.6 + brown * 1.2
            p += 2 * .pi * low * (1 + exp(-t * 8)) / sampleRate
            v += sin(p) * exp(-t * 3.5) * 0.9
            if crackle.next() > 0.992 { v += crackle.next() * 0.8 * (1 - u) }
            let amp = exp(-t * 3.2 / duration) * (t < 0.01 ? t / 0.01 : 1)
            out[i] = Float(v * amp * envelope(t, attack: 0.001, release: duration * 0.3, duration: duration))
        }
        normalize(&out, peak: 0.75)
        return out
    }

    // MARK: - Sensors and drives

    static func scan() -> [Float] {
        let duration = 0.7
        let n = count(duration)
        var out = [Float](repeating: 0, count: n)
        var p = 0.0
        for i in 0..<n {
            let t = Double(i) / sampleRate
            var f = 0.0
            var a = 0.0
            if t < 0.14 {
                f = 900 + 600 * (t / 0.14)
                a = 1
            } else if t > 0.18 && t < 0.32 {
                f = 1500 + 600 * ((t - 0.18) / 0.14)
                a = 1
            } else {
                f = 1500
                a = 0
            }
            p += 2 * .pi * f / sampleRate
            out[i] = Float(sin(p) * a * 0.6)
        }
        addEcho(&out, delay: 0.17, feedback: 0.35, taps: 2)
        normalize(&out, peak: 0.4)
        return out
    }

    static func sweep() -> [Float] {
        let duration = 1.8
        let n = count(duration)
        var out = [Float](repeating: 0, count: n)
        var p = 0.0
        for i in 0..<n {
            let t = Double(i) / sampleRate
            p += 2 * .pi * (1050 - 60 * t) / sampleRate
            let v = (sin(p) + 0.3 * sin(2 * p)) * exp(-t * 3.2)
            out[i] = Float(v * envelope(t, attack: 0.004, release: 0.3, duration: duration))
        }
        addEcho(&out, delay: 0.38, feedback: 0.3, taps: 2)
        normalize(&out, peak: 0.5)
        return out
    }

    static func shroud(rising: Bool) -> [Float] {
        let duration = 1.4
        let n = count(duration)
        var out = [Float](repeating: 0, count: n)
        var noise = Noise(seed: 59)
        var lp = OnePole()
        var hp = OnePole()
        var p = 0.0
        for i in 0..<n {
            let t = Double(i) / sampleRate
            let u = t / duration
            let k = rising ? u : 1 - u
            let low = lp.lowpass(noise.next(), cutoff: 300 + 2700 * k)
            let band = low - hp.lowpass(low, cutoff: 150 + 1200 * k)
            p += 2 * .pi * (400 + 1400 * k) / sampleRate
            let v = band * 1.6 + 0.2 * sin(p) * sin(2 * .pi * 6 * t)
            out[i] = Float(v * sin(.pi * u))
        }
        normalize(&out, peak: 0.45)
        return out
    }

    static func jumpCharge() -> [Float] {
        let duration = 2.0
        let n = count(duration)
        var out = [Float](repeating: 0, count: n)
        var p = 0.0
        for i in 0..<n {
            let t = Double(i) / sampleRate
            let u = t / duration
            p += 2 * .pi * (180 + 1220 * u * u) / sampleRate
            let trem = 0.65 + 0.35 * sin(2 * .pi * (4 + 18 * u) * t)
            let v = (sin(p) + 0.35 * sin(2 * p)) * trem
            out[i] = Float(v * envelope(t, attack: 0.1, release: 0.15, duration: duration))
        }
        normalize(&out, peak: 0.4)
        return out
    }

    static func jump(reverse: Bool) -> [Float] {
        let duration = 1.1
        let n = count(duration)
        var out = [Float](repeating: 0, count: n)
        var p = 0.0
        var pt = 0.0
        var noise = Noise(seed: 71)
        var lp = OnePole()
        for i in 0..<n {
            let t = Double(i) / sampleRate
            let u = t / duration
            let k = reverse ? u : 1 - u
            p += 2 * .pi * (200 + 2200 * k * k) / sampleRate
            pt += 2 * .pi * 70 / sampleRate
            var v = sin(p) * 0.5 * (reverse ? u : 1 - u)
            v += sin(pt) * exp(-t * 4) * 0.8
            v += lp.lowpass(noise.next(), cutoff: 800 + 2000 * k) * 0.6 * sin(.pi * u)
            out[i] = Float(v * envelope(t, attack: 0.005, release: 0.2, duration: duration))
        }
        normalize(&out, peak: 0.55)
        return out
    }

    // MARK: - Alerts and interface

    static func klaxon() -> [Float] {
        let whoop = 0.42
        let gap = 0.08
        let duration = (whoop + gap) * 2
        let n = count(duration)
        var out = [Float](repeating: 0, count: n)
        var p = 0.0
        for i in 0..<n {
            let t = Double(i) / sampleRate
            let local = t.truncatingRemainder(dividingBy: whoop + gap)
            guard local < whoop else { continue }
            let u = local / whoop
            p += 2 * .pi * (380 + 340 * u) / sampleRate
            let v = tanh(3 * sin(p)) * 0.7 + 0.3 * sin(2 * p)
            out[i] = Float(v * envelope(local, attack: 0.02, release: 0.06, duration: whoop))
        }
        normalize(&out, peak: 0.4)
        return out
    }

    static func beeps(freq: Double, count beeps: Int, length: Double, gap: Double) -> [Float] {
        let duration = Double(beeps) * (length + gap)
        let n = count(duration)
        var out = [Float](repeating: 0, count: n)
        for i in 0..<n {
            let t = Double(i) / sampleRate
            let local = t.truncatingRemainder(dividingBy: length + gap)
            guard local < length else { continue }
            let v = sin(2 * .pi * freq * t) + 0.2 * sin(2 * .pi * freq * 2 * t)
            out[i] = Float(v * envelope(local, attack: 0.005, release: 0.02, duration: length))
        }
        normalize(&out, peak: 0.35)
        return out
    }

    static func hailChirp() -> [Float] {
        let tones = [660.0, 880.0, 1100.0]
        let length = 0.075
        let gap = 0.035
        let duration = Double(tones.count) * (length + gap) + 0.1
        let n = count(duration)
        var out = [Float](repeating: 0, count: n)
        for i in 0..<n {
            let t = Double(i) / sampleRate
            let idx = Int(t / (length + gap))
            guard idx < tones.count else { continue }
            let local = t - Double(idx) * (length + gap)
            guard local < length else { continue }
            let v = sin(2 * .pi * tones[idx] * t)
            out[i] = Float(v * envelope(local, attack: 0.006, release: 0.02, duration: length))
        }
        normalize(&out, peak: 0.3)
        return out
    }

    static func alarm() -> [Float] {
        let seg = 0.15
        let duration = seg * 4
        let n = count(duration)
        var out = [Float](repeating: 0, count: n)
        for i in 0..<n {
            let t = Double(i) / sampleRate
            let k = Int(t / seg) % 2
            let f = k == 0 ? 620.0 : 930.0
            let local = t.truncatingRemainder(dividingBy: seg)
            let v = tanh(4 * sin(2 * .pi * f * t))
            out[i] = Float(v * envelope(local, attack: 0.005, release: 0.01, duration: seg))
        }
        normalize(&out, peak: 0.35)
        return out
    }

    static func click() -> [Float] {
        let duration = 0.035
        let n = count(duration)
        var out = [Float](repeating: 0, count: n)
        for i in 0..<n {
            let t = Double(i) / sampleRate
            out[i] = Float(sin(2 * .pi * 2200 * t) * exp(-t * 140))
        }
        normalize(&out, peak: 0.25)
        return out
    }

    static func arpeggio(_ notes: [Double], noteLength: Double, tail: Double) -> [Float] {
        let duration = Double(notes.count) * noteLength + tail
        let n = count(duration)
        var out = [Float](repeating: 0, count: n)
        for (k, f) in notes.enumerated() {
            let start = Double(k) * noteLength
            let s0 = Int(start * sampleRate)
            for i in s0..<n {
                let t = Double(i) / sampleRate - start
                let tone = sin(2 * .pi * f * t) + 0.3 * sin(2 * .pi * f * 2 * t) + 0.12 * sin(2 * .pi * f * 3 * t)
                let v = tone * exp(-t * 1.6) * min(1, t / 0.01)
                out[i] += Float(v * 0.5)
            }
        }
        addEcho(&out, delay: 0.21, feedback: 0.3, taps: 3)
        normalize(&out, peak: 0.45)
        return out
    }

    /// A seamless six-second loop of low bridge hum.
    static func ambientLoop() -> [Float] {
        let loop = 6.0
        let fade = 0.5
        let total = count(loop + fade)
        var raw = [Float](repeating: 0, count: total)
        var noise = Noise(seed: 2024)
        var lp = OnePole()
        var brown = 0.0
        for i in 0..<total {
            let t = Double(i) / sampleRate
            let swell = 0.8 + 0.2 * sin(2 * .pi * t / loop)
            var v = 0.5 * sin(2 * .pi * 55 * t) + 0.25 * sin(2 * .pi * 110 * t) + 0.1 * sin(2 * .pi * 165 * t)
            v *= swell
            brown = brown * 0.996 + noise.next() * 0.04
            v += lp.lowpass(brown, cutoff: 300) * 2.0
            raw[i] = Float(v)
        }
        let n = count(loop)
        let x = count(fade)
        var out = [Float](repeating: 0, count: n)
        for i in 0..<n {
            if i < x {
                let a = Float(Double(i) / Double(x))
                out[i] = raw[i] * a + raw[i + n] * (1 - a)
            } else {
                out[i] = raw[i]
            }
        }
        normalize(&out, peak: 0.35)
        return out
    }
}
