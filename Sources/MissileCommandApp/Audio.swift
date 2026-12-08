import AVFoundation
import Foundation
import MissileCommandCore
import os

/// Real-time 48 kHz multi-waveform analog/chip synthesiser with hall reverb.
final class AudioEngine {
    enum Wave: UInt8 { case square, noise, periodic, triangle, sine, warmSaw, fmPad }

    struct Voice {
        var active = false
        var wave: Wave = .square
        var delay: Double = 0
        var t: Double = 0
        var dur: Double = 0.1
        var f0: Double = 440
        var f1: Double = 440
        var vol: Double = 0.2
        var attack: Double = 0.002
        var curve: Double = 1
        var duty: Double = 0.5
        var phase: Double = 0
        var lfsr: UInt16 = 0x4000
        var noiseOut: Double = 1
        var pan: Double = 0
        var vib: Double = 0
        var vibRate: Double = 0
        var lp: Double = 0
        var lpCoef: Double = 0.6
    }

    var masterMuted = false
    var flyerOn = false
    var flyerPan = 0.0
    var smartBombOn = false
    var smartBombPan = 0.0
    var musicVolume: Double = 0.48

    private let engine = AVAudioEngine()
    private var source: AVAudioSourceNode!
    private let reverb = AVAudioUnitReverb()
    private let lock = OSAllocatedUnfairLock()
    private var pending: [Voice] = []
    private var voices = [Voice](repeating: Voice(), count: 32)
    private let sampleRate: Double = 48_000

    private var flyerPhase = 0.0
    private var flyerLfo = 0.0
    private var flyerLevel = 0.0
    private var sbPhase = 0.0
    private var sbLfo = 0.0
    private var sbLevel = 0.0

    private var song: Song?
    private var songStep = 0
    private var stepClock = 0.0
    private var songLoop = true
    private var pendingSong: (Song?, Bool)?
    private var musicVoices = [MusicVoice](repeating: MusicVoice(), count: 4)

    private(set) var running = false

    init() {
        let fmt = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2)!
        source = AVAudioSourceNode(format: fmt) { [unowned self] _, _, frameCount, abl -> OSStatus in
            self.render(frames: Int(frameCount), abl: abl)
            return noErr
        }
        engine.attach(source)
        engine.attach(reverb)
        reverb.loadFactoryPreset(.mediumHall)
        reverb.wetDryMix = 22
        engine.connect(source, to: reverb, format: fmt)
        engine.connect(reverb, to: engine.mainMixerNode, format: fmt)
        engine.mainMixerNode.outputVolume = 0.9
    }

    func start() {
        guard !running else { return }
        do {
            try engine.start()
            running = true
        } catch {
            NSLog("Missile Command: audio unavailable: \(error)")
        }
    }

    func play(_ v: Voice) {
        guard !masterMuted else { return }
        lock.withLock {
            if pending.count < 64 { pending.append(v) }
        }
    }

    func startSong(_ s: Song?, loop: Bool) {
        lock.withLock { pendingSong = (s, loop) }
    }

    // MARK: - Game SFX

    func siloLaunch(_ slot: SiloSlot, pan: Double) {
        let f0 = slot == .center ? 520.0 : 340.0
        let f1 = slot == .center ? 130.0 : 90.0
        play(Voice(active: true, wave: .noise, dur: 0.22, f0: 2800, f1: 520, vol: 0.14, curve: 1.5, pan: pan, lpCoef: 0.25))
        play(Voice(active: true, wave: .triangle, dur: 0.18, f0: f0, f1: f1, vol: 0.14, curve: 1.2, pan: pan, lpCoef: 0.30))
    }

    func explosion(intensity: Float, pan: Double) {
        let k = Double(min(1.5, max(0.3, intensity)))
        play(Voice(active: true, wave: .noise, dur: 0.45 + 0.25 * k, f0: 2200, f1: 120, vol: 0.18 * k, curve: 1.5, pan: pan, lpCoef: 0.22))
        play(Voice(active: true, wave: .sine, dur: 0.36, f0: 115, f1: 38, vol: 0.14 * k, curve: 1.4, pan: pan, lpCoef: 0.18))
    }

    func cityDestroyed(pan: Double) {
        play(Voice(active: true, wave: .noise, dur: 0.85, f0: 1900, f1: 70, vol: 0.32, curve: 1.4, pan: pan, lpCoef: 0.25))
        play(Voice(active: true, wave: .triangle, dur: 0.58, f0: 210, f1: 48, vol: 0.20, curve: 1.1, pan: pan, vib: 0.04, vibRate: 12, lpCoef: 0.22))
    }

    func siloDestroyed(pan: Double) {
        play(Voice(active: true, wave: .noise, dur: 0.65, f0: 2200, f1: 90, vol: 0.28, curve: 1.4, pan: pan, lpCoef: 0.25))
        play(Voice(active: true, wave: .triangle, dur: 0.42, f0: 190, f1: 55, vol: 0.17, curve: 1.2, pan: pan, lpCoef: 0.22))
    }

    func waveStart() {
        for (i, f) in [293.66, 392.0, 587.33].enumerated() {
            play(Voice(active: true, wave: .warmSaw, delay: Double(i) * 0.09, dur: 0.14, f0: f, f1: f,
                       vol: 0.13, attack: 0.008, lpCoef: 0.22))
        }
    }

    func lowAmmo() {
        for i in 0..<2 {
            play(Voice(active: true, wave: .triangle, delay: Double(i) * 0.09, dur: 0.07, f0: 523.25, f1: 440,
                       vol: 0.12, lpCoef: 0.28))
        }
    }

    func emptySilo() {
        play(Voice(active: true, wave: .triangle, dur: 0.09, f0: 130, f1: 88, vol: 0.13, lpCoef: 0.22))
    }

    func bonusMissileTick(_ index: Int) {
        let f = 261.63 + Double(min(index, 24)) * 16.0
        play(Voice(active: true, wave: .triangle, dur: 0.045, f0: f, f1: f, vol: 0.10, lpCoef: 0.30))
    }

    func bonusCityTick(_ index: Int) {
        let f = 329.63 * pow(1.10, Double(index))
        play(Voice(active: true, wave: .warmSaw, dur: 0.12, f0: f, f1: f * 1.04, vol: 0.14, lpCoef: 0.24))
    }

    func bonusCityAwarded() {
        for (i, f) in [392.0, 493.88, 587.33, 783.99].enumerated() {
            play(Voice(active: true, wave: .warmSaw, delay: Double(i) * 0.08, dur: 0.14, f0: f, f1: f,
                       vol: 0.15, attack: 0.008, lpCoef: 0.22))
        }
    }

    func gameOverBlast() {
        play(Voice(active: true, wave: .noise, dur: 1.6, f0: 1800, f1: 50, vol: 0.42, curve: 1.2, lpCoef: 0.24))
        play(Voice(active: true, wave: .triangle, dur: 1.3, f0: 160, f1: 32, vol: 0.24, curve: 0.9, vib: 0.05, vibRate: 7, lpCoef: 0.20))
    }

    func smartBombAlert() {
        play(Voice(active: true, wave: .fmPad, dur: 0.15, f0: 520, f1: 740, vol: 0.12, lpCoef: 0.26))
    }

    func menuMove() {
        play(Voice(active: true, wave: .sine, dur: 0.04, f0: 540, f1: 540, vol: 0.09, lpCoef: 0.35))
    }

    func menuSelect() {
        play(Voice(active: true, wave: .triangle, dur: 0.05, f0: 440, f1: 440, vol: 0.11, lpCoef: 0.30))
        play(Voice(active: true, wave: .triangle, delay: 0.05, dur: 0.09, f0: 660, f1: 660, vol: 0.11, lpCoef: 0.30))
    }

    // MARK: - Render Thread

    private func render(frames: Int, abl: UnsafeMutablePointer<AudioBufferList>) {
        let buffers = UnsafeMutableAudioBufferListPointer(abl)
        guard buffers.count >= 2,
              let l = buffers[0].mData?.assumingMemoryBound(to: Float.self),
              let r = buffers[1].mData?.assumingMemoryBound(to: Float.self) else { return }

        lock.withLock {
            for v in pending {
                if let i = voices.firstIndex(where: { !$0.active }) { voices[i] = v }
            }
            pending.removeAll(keepingCapacity: true)
            if let ps = pendingSong {
                song = ps.0
                songLoop = ps.1
                songStep = 0
                stepClock = 0
                for i in musicVoices.indices { musicVoices[i].gate = false }
                pendingSong = nil
            }
        }

        let dt = 1.0 / sampleRate
        let muted = masterMuted
        let flyTarget = (!muted && flyerOn) ? 1.0 : 0.0
        let sbTarget = (!muted && smartBombOn) ? 1.0 : 0.0
        let musicVol = muted ? 0 : musicVolume

        for n in 0..<frames {
            var outL = 0.0, outR = 0.0

            for i in voices.indices where voices[i].active {
                var v = voices[i]
                if v.delay > 0 { v.delay -= dt; voices[i] = v; continue }
                let x = v.t / v.dur
                if x >= 1 { v.active = false; voices[i] = v; continue }

                var f = v.f0 * pow(v.f1 / v.f0, x)
                if v.vib > 0 { f *= 1 + v.vib * sin(v.t * v.vibRate * 2 * .pi) }
                var s: Double
                switch v.wave {
                case .square:
                    v.phase += f * dt
                    if v.phase >= 1 { v.phase -= 1 }
                    s = polyBlepSquare(phase: v.phase, inc: f * dt, duty: v.duty)
                case .triangle:
                    v.phase += f * dt
                    if v.phase >= 1 { v.phase -= 1 }
                    s = 1.0 - 4.0 * abs(v.phase - 0.5)
                case .sine:
                    v.phase += f * dt
                    if v.phase >= 1 { v.phase -= 1 }
                    s = sin(v.phase * 2 * .pi)
                case .warmSaw:
                    v.phase += f * dt
                    if v.phase >= 1 { v.phase -= 1 }
                    s = (2.0 * v.phase - 1.0) * 0.65 + sin(v.phase * 2 * .pi) * 0.35
                case .fmPad:
                    v.phase += f * dt
                    if v.phase >= 1 { v.phase -= 1 }
                    let mod = sin(v.phase * 4 * .pi) * 0.55
                    s = sin(v.phase * 2 * .pi + mod)
                case .noise, .periodic:
                    v.phase += f * dt
                    while v.phase >= 1 {
                        v.phase -= 1
                        let fb: UInt16 = v.wave == .noise ? ((v.lfsr ^ (v.lfsr >> 1)) & 1) : (v.lfsr & 1)
                        v.lfsr = (v.lfsr >> 1) | (fb << 14)
                        if v.wave == .periodic && v.lfsr == 0 { v.lfsr = 0x4000 }
                        v.noiseOut = (v.lfsr & 1) == 1 ? 1 : -1
                    }
                    s = v.noiseOut
                }
                v.lp += (s - v.lp) * v.lpCoef
                let env = min(1, v.t / v.attack) * pow(1 - x, v.curve)
                let amp = v.lp * env * v.vol
                outL += amp * (1 - max(0, v.pan))
                outR += amp * (1 + min(0, v.pan))
                v.t += dt
                voices[i] = v
            }

            flyerLevel += (flyTarget - flyerLevel) * 0.002
            if flyerLevel > 0.001 {
                flyerLfo += 4.5 * dt
                let f = 150 + 48 * sin(flyerLfo * 2 * .pi)
                flyerPhase += f * dt
                let ph = flyerPhase - floor(flyerPhase)
                let s = (1.0 - 4.0 * abs(ph - 0.5)) * 0.055 * flyerLevel
                outL += s * (1 - max(0, flyerPan))
                outR += s * (1 + min(0, flyerPan))
            }

            sbLevel += (sbTarget - sbLevel) * 0.002
            if sbLevel > 0.001 {
                sbLfo += 9.5 * dt
                let f = 360 + 115 * sin(sbLfo * 2 * .pi)
                sbPhase += f * dt
                let ph = sbPhase - floor(sbPhase)
                let s = sin(ph * 2 * .pi) * 0.045 * sbLevel
                outL += s * (1 - max(0, smartBombPan))
                outR += s * (1 + min(0, smartBombPan))
            }

            if let song {
                stepClock += dt
                if stepClock >= song.stepDuration {
                    stepClock -= song.stepDuration
                    advanceSong(song)
                }
                for i in musicVoices.indices {
                    let s = musicVoices[i].sample(dt: dt) * musicVol
                    outL += s * (1 - max(0, musicVoices[i].pan))
                    outR += s * (1 + min(0, musicVoices[i].pan))
                }
            }

            l[n] = Float(tanh(outL * 1.1))
            r[n] = Float(tanh(outR * 1.1))
        }
    }

    private func advanceSong(_ s: Song) {
        songStep += 1
        if songStep >= s.length {
            if songLoop { songStep = 0 } else { song = nil; for i in musicVoices.indices { musicVoices[i].gate = false }; return }
        }
        for (ch, track) in s.tracks.enumerated() where ch < musicVoices.count {
            let note = track[songStep % track.count]
            if note > 0 { musicVoices[ch].trigger(midi: note, config: s.voices[ch]) }
            else if note == 0 { musicVoices[ch].gate = false }
        }
    }

    @inline(__always)
    private func polyBlepSquare(phase: Double, inc: Double, duty: Double) -> Double {
        var v = phase < duty ? 1.0 : -1.0
        v += polyBlep(phase, inc)
        var p2 = phase - duty
        if p2 < 0 { p2 += 1 }
        v -= polyBlep(p2, inc)
        return v
    }

    @inline(__always)
    private func polyBlep(_ t: Double, _ dt: Double) -> Double {
        if t < dt { let x = t / dt; return x + x - x * x - 1 }
        if t > 1 - dt { let x = (t - 1) / dt; return x * x + x + x + 1 }
        return 0
    }
}

struct VoiceConfig {
    var wave: AudioEngine.Wave
    var duty: Double
    var volume: Double
    var attack: Double = 0.012
    var decay: Double
    var sustain: Double
    var release: Double
    var pan: Double
    var vibrato: Double = 0
    var lpCoef: Double = 0.16
}

struct MusicVoice {
    var gate = false
    var freq = 440.0
    var phase = 0.0
    var level = 0.0
    var t = 0.0
    var cfg = VoiceConfig(wave: .triangle, duty: 0.5, volume: 0, decay: 0.1, sustain: 0.5, release: 0.1, pan: 0)
    var lfsr: UInt16 = 0x4000
    var out = 1.0
    var lp = 0.0
    var pan: Double { cfg.pan }

    mutating func trigger(midi: Int, config: VoiceConfig) {
        cfg = config
        freq = 440 * pow(2, Double(midi - 69) / 12)
        gate = true
        t = 0
    }

    mutating func sample(dt: Double) -> Double {
        if gate {
            let env = t < cfg.decay ? 1 - (1 - cfg.sustain) * (t / cfg.decay) : cfg.sustain
            let target = env * min(1, t / max(0.002, cfg.attack))
            level += (target - level) * 0.025
        } else {
            level -= level * min(1, dt / max(0.005, cfg.release) * 4)
        }
        t += dt
        if level < 0.0005 { return 0 }
        var f = freq
        if cfg.vibrato > 0 && t > 0.15 { f *= 1 + cfg.vibrato * sin(t * 2 * .pi * 5.0) }
        phase += f * dt
        var s: Double
        switch cfg.wave {
        case .triangle:
            if phase >= 1 { phase -= floor(phase) }
            s = 1.0 - 4.0 * abs(phase - 0.5)
        case .sine:
            if phase >= 1 { phase -= floor(phase) }
            s = sin(phase * 2 * .pi)
        case .warmSaw:
            if phase >= 1 { phase -= floor(phase) }
            s = (2.0 * phase - 1.0) * 0.65 + sin(phase * 2 * .pi) * 0.35
        case .fmPad:
            if phase >= 1 { phase -= floor(phase) }
            s = sin(phase * 2 * .pi + sin(phase * 4 * .pi) * 0.50)
        case .square:
            if phase >= 1 { phase -= floor(phase) }
            var v = phase < cfg.duty ? 1.0 : -1.0
            let inc = f * dt
            func blep(_ t: Double) -> Double {
                if t < inc { let x = t / inc; return x + x - x * x - 1 }
                if t > 1 - inc { let x = (t - 1) / inc; return x * x + x + x + 1 }
                return 0
            }
            v += blep(phase)
            var p2 = phase - cfg.duty
            if p2 < 0 { p2 += 1 }
            v -= blep(p2)
            s = v
        case .noise, .periodic:
            while phase >= 1 {
                phase -= 1
                let fb = (lfsr ^ (lfsr >> 1)) & 1
                lfsr = (lfsr >> 1) | (fb << 14)
                out = (lfsr & 1) == 1 ? 1 : -1
            }
            s = out
        }
        lp += (s - lp) * cfg.lpCoef
        return lp * level * cfg.volume
    }
}

struct Song {
    var stepDuration: Double
    var tracks: [[Int]]
    var voices: [VoiceConfig]
    var length: Int { tracks.map(\.count).max() ?? 0 }

    static func parse(_ text: String) -> [Int] {
        text.split(whereSeparator: { $0 == " " || $0 == "\n" || $0 == "|" }).map { tok -> Int in
            if tok == "-" { return -1 }
            if tok == "." { return 0 }
            if tok == "x" { return 100 }
            return midi(String(tok))
        }
    }

    static func midi(_ s: String) -> Int {
        let names: [Character: Int] = ["C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11]
        var chars = Array(s)
        guard let base = names[chars.removeFirst()] else { return 0 }
        var semis = base
        if let c = chars.first, c == "#" { semis += 1; chars.removeFirst() } else if let c = chars.first, c == "b" { semis -= 1; chars.removeFirst() }
        let octave = Int(String(chars)) ?? 4
        return (octave + 1) * 12 + semis
    }

    /// Warm lower-register analog synth theme for MISSILE COMMAND (D3-F4 lead over D1-D2 bass).
    static let title: Song = {
        let lead = """
        D4 - A3 - Bb3 - C4 - | D4 - - - A3 - F3 - | G3 - A3 - Bb3 - D4 - | C#4 - - - A3 - . . |
        D4 - E4 - F4 - D4 - | C4 - D4 - E4 - C4 - | Bb3 - C4 - D4 - Bb3 - | A3 - - - . . . . |
        F4 - E4 D4 C4 - A3 - | Bb3 - C4 D4 A3 - F3 - | G3 - A3 Bb3 A3 - G3 - | D4 - - - . . . .
        """
        let bass = """
        D1 . D2 . A1 . D2 . | D1 . D2 . F1 . A1 . | G1 . D2 . G1 . Bb1 . | A1 . E2 . A1 . . . |
        D1 . A1 . D2 . A1 . | C1 . G1 . C2 . G1 . | Bb1 . F2 . Bb1 . F2 . | A1 . E2 . A1 . . . |
        F1 . C2 . A1 . F1 . | Bb1 . F2 . F1 . C2 . | G1 . D2 . A1 . E1 . | D1 . A1 . D1 . . .
        """
        let arp = String(repeating: "D3 F3 A3 F3 D3 F3 A3 F3 | ", count: 6)
        let drums = String(repeating: "x . . x . . x . | ", count: 12)
        return Song(
            stepDuration: 60.0 / 128.0 / 2.0,
            tracks: [parse(lead), parse(bass), parse(arp), parse(drums).map { $0 == 100 ? 60 : $0 }],
            voices: [
                VoiceConfig(wave: .warmSaw, duty: 0.5, volume: 0.16, attack: 0.018, decay: 0.28, sustain: 0.58, release: 0.12, pan: -0.1, vibrato: 0.004, lpCoef: 0.14),
                VoiceConfig(wave: .triangle, duty: 0.5, volume: 0.20, attack: 0.008, decay: 0.14, sustain: 0.45, release: 0.06, pan: 0.1, lpCoef: 0.12),
                VoiceConfig(wave: .fmPad, duty: 0.5, volume: 0.07, attack: 0.024, decay: 0.09, sustain: 0.28, release: 0.05, pan: 0.22, lpCoef: 0.10),
                VoiceConfig(wave: .noise, duty: 0.5, volume: 0.045, attack: 0.002, decay: 0.035, sustain: 0.0, release: 0.02, pan: 0, lpCoef: 0.08)
            ])
    }()

    static let gameOver: Song = {
        let lead = "A3 - - F3 - - G3 - - E3 - - D3 - - - . . . ."
        let bass = "D2 - - - - - A1 - - - - - D2 - - - . . . ."
        return Song(
            stepDuration: 60.0 / 104.0 / 2.0,
            tracks: [parse(lead), parse(bass)],
            voices: [
                VoiceConfig(wave: .warmSaw, duty: 0.5, volume: 0.16, attack: 0.015, decay: 0.32, sustain: 0.5, release: 0.22, pan: 0, lpCoef: 0.14),
                VoiceConfig(wave: .triangle, duty: 0.5, volume: 0.18, attack: 0.01, decay: 0.25, sustain: 0.45, release: 0.20, pan: 0, lpCoef: 0.12)
            ])
    }()
}
