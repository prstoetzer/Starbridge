// SoundEngine.swift — plays the synthesized effects through AVAudioEngine
// and speaks optional bridge-crew callouts.

import AVFoundation

final class SoundEngine {
    private let engine = AVAudioEngine()
    private let format: AVAudioFormat?
    private var voices: [AVAudioPlayerNode] = []
    private var busyUntil: [TimeInterval] = []
    private var lastPlayed: [SoundCue: TimeInterval] = [:]
    private var buffers: [SoundCue: AVAudioPCMBuffer] = [:]
    private let ambient = AVAudioPlayerNode()
    private var ambientBuffer: AVAudioPCMBuffer?
    private var ambientPlaying = false
    private var running = false
    private let speech = AVSpeechSynthesizer()
    private var configObserver: NSObjectProtocol?

    init() {
        format = AVAudioFormat(standardFormatWithSampleRate: Synth.sampleRate, channels: 1)
        guard let format = format else { return }
        for _ in 0..<18 {
            let p = AVAudioPlayerNode()
            engine.attach(p)
            engine.connect(p, to: engine.mainMixerNode, format: format)
            voices.append(p)
            busyUntil.append(0)
        }
        engine.attach(ambient)
        engine.connect(ambient, to: engine.mainMixerNode, format: format)
        for cue in SoundCue.allCases {
            buffers[cue] = makeBuffer(Synth.render(cue), format: format)
        }
        ambientBuffer = makeBuffer(Synth.ambientLoop(), format: format)
        setVolume(UserDefaults.standard.double(forKey: SettingsKey.volume))
        startEngine()
        configObserver = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange,
                                                                object: engine, queue: .main) { [weak self] _ in
            self?.restart()
        }
    }

    deinit {
        if let o = configObserver {
            NotificationCenter.default.removeObserver(o)
        }
    }

    private func makeBuffer(_ samples: [Float], format: AVAudioFormat) -> AVAudioPCMBuffer? {
        guard !samples.isEmpty,
              let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)),
              let channel = buf.floatChannelData?[0] else { return nil }
        buf.frameLength = AVAudioFrameCount(samples.count)
        for i in 0..<samples.count {
            channel[i] = samples[i]
        }
        return buf
    }

    private func startEngine() {
        guard !running else { return }
        engine.prepare()
        do {
            try engine.start()
            running = true
        } catch {
            running = false
        }
    }

    private func restart() {
        let wasAmbient = ambientPlaying
        running = false
        ambientPlaying = false
        startEngine()
        if wasAmbient { startAmbient() }
    }

    func setVolume(_ v: Double) {
        engine.mainMixerNode.outputVolume = Float(max(0, min(1, v)))
    }

    func play(_ cue: SoundCue, gain: Float = 1, pan: Float = 0) {
        guard running, let buf = buffers[cue], !voices.isEmpty else { return }
        if !engine.isRunning {
            running = false
            startEngine()
            if !running { return }
        }
        let now = ProcessInfo.processInfo.systemUptime
        if let last = lastPlayed[cue], now - last < 0.035 { return }
        lastPlayed[cue] = now
        // Prefer an idle voice; otherwise cut off the one closest to finishing.
        var index = 0
        var earliest = Double.infinity
        for i in voices.indices {
            if busyUntil[i] <= now {
                index = i
                break
            }
            if busyUntil[i] < earliest {
                earliest = busyUntil[i]
                index = i
            }
        }
        let v = voices[index]
        v.stop()
        v.volume = max(0, min(1, gain))
        v.pan = max(-1, min(1, pan))
        v.scheduleBuffer(buf, at: nil, options: [], completionHandler: nil)
        v.play()
        busyUntil[index] = now + Double(buf.frameLength) / Synth.sampleRate
    }

    func startAmbient() {
        guard running, !ambientPlaying, let b = ambientBuffer else { return }
        ambient.volume = 0.55
        ambient.scheduleBuffer(b, at: nil, options: .loops, completionHandler: nil)
        ambient.play()
        ambientPlaying = true
    }

    func stopAmbient() {
        ambient.stop()
        ambientPlaying = false
    }

    func speak(_ text: String) {
        if speech.isSpeaking {
            speech.stopSpeaking(at: .word)
        }
        let u = AVSpeechUtterance(string: text)
        u.rate = 0.52
        u.pitchMultiplier = 0.95
        u.volume = 0.9
        if let voice = AVSpeechSynthesisVoice(language: "en-US") {
            u.voice = voice
        }
        speech.speak(u)
    }

    func stopSpeech() {
        if speech.isSpeaking {
            speech.stopSpeaking(at: .immediate)
        }
    }
}
