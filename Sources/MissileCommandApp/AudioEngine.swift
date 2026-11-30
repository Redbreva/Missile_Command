import AVFoundation
import Foundation
import MissileCommandCore
import os

private enum VoiceKind: UInt8 {
    case inactive = 0
    case launchNoise
    case explosionRumble
    case toneSweep
    case squareBlip
}

private struct SynthVoice {
    var kind: VoiceKind = .inactive
    var age: Float = 0
    var duration: Float = 0
    var freqStart: Float = 0
    var freqEnd: Float = 0
    var phase: Float = 0
    var filterState: Float = 0
    var filterCutoff: Float = 0.2
    var gain: Float = 0
    var pan: Float = 0
    var lfsr: UInt32 = 0x1FFFF
    var delay: Float = 0
}

private final class AudioSynthKernel: @unchecked Sendable {
    private var lock = os_unfair_lock_s()
    private var sampleRate: Float = 48_000.0
    private var voices: [SynthVoice]
    private var isMuted: Bool = false
    private var masterVolume: Float = 0.8

    // Continuous ambient oscillators
    private var flyerActive: Bool = false
    private var flyerPan: Float = 0
    private var flyerPhase: Float = 0
    private var flyerLfoPhase: Float = 0

    private var smartBombActive: Bool = false
    private var smartBombPan: Float = 0
    private var smartBombPhase: Float = 0
    private var smartBombLfoPhase: Float = 0

    private var ambientLFSR: UInt32 = 0x15A3B

    init(voiceCount: Int = 32) {
        self.voices = Array(repeating: SynthVoice(), count: voiceCount)
    }

    func setSampleRate(_ rate: Float) {
        os_unfair_lock_lock(&lock)
        sampleRate = max(8_000.0, rate)
        os_unfair_lock_unlock(&lock)
    }

    func setMuted(_ muted: Bool) {
        os_unfair_lock_lock(&lock)
        isMuted = muted
        os_unfair_lock_unlock(&lock)
    }

    func setMasterVolume(_ volume: Float) {
        os_unfair_lock_lock(&lock)
        masterVolume = min(1.0, max(0.0, volume))
        os_unfair_lock_unlock(&lock)
    }

    func updateAmbient(flyerActive: Bool, flyerPan: Float, smartBombActive: Bool, smartBombPan: Float) {
        os_unfair_lock_lock(&lock)
        self.flyerActive = flyerActive
        self.flyerPan = max(-1.0, min(1.0, flyerPan))
        self.smartBombActive = smartBombActive
        self.smartBombPan = max(-1.0, min(1.0, smartBombPan))
        os_unfair_lock_unlock(&lock)
    }

    func trigger(_ event: GameSoundEvent) {
        os_unfair_lock_lock(&lock)
        defer { os_unfair_lock_unlock(&lock) }

        switch event {
        case let .siloLaunch(slot, pan):
            let isFast = (slot == .center)
            spawnVoice(
                kind: .launchNoise,
                duration: isFast ? 0.24 : 0.30,
                freqStart: isFast ? 1500 : 1050,
                freqEnd: isFast ? 320 : 210,
                filterCutoff: isFast ? 0.28 : 0.19,
                gain: 0.32,
                pan: pan
            )
            spawnVoice(
                kind: .toneSweep,
                duration: isFast ? 0.14 : 0.18,
                freqStart: isFast ? 720 : 520,
                freqEnd: isFast ? 280 : 190,
                gain: 0.16,
                pan: pan
            )

        case let .explosion(intensity, pan):
            let dur = 0.42 + intensity * 0.48
            spawnVoice(
                kind: .explosionRumble,
                duration: dur,
                freqStart: 105 + intensity * 25,
                freqEnd: 26,
                filterCutoff: 0.08 + intensity * 0.09,
                gain: 0.34 * max(0.45, intensity),
                pan: pan
            )

        case let .cityDestroyed(pan):
            spawnVoice(
                kind: .explosionRumble,
                duration: 1.05,
                freqStart: 120,
                freqEnd: 22,
                filterCutoff: 0.16,
                gain: 0.55,
                pan: pan
            )
            spawnVoice(
                kind: .toneSweep,
                duration: 0.55,
                freqStart: 240,
                freqEnd: 42,
                gain: 0.28,
                pan: pan
            )

        case let .siloDestroyed(pan):
            spawnVoice(
                kind: .explosionRumble,
                duration: 0.85,
                freqStart: 130,
                freqEnd: 28,
                filterCutoff: 0.14,
                gain: 0.45,
                pan: pan
            )

        case .waveStart:
            // Dual-stage classic arcade alert siren
            spawnVoice(kind: .squareBlip, duration: 0.16, freqStart: 380, freqEnd: 760, gain: 0.20, pan: 0, delay: 0.0)
            spawnVoice(kind: .squareBlip, duration: 0.18, freqStart: 760, freqEnd: 480, gain: 0.20, pan: 0, delay: 0.16)
            spawnVoice(kind: .squareBlip, duration: 0.22, freqStart: 480, freqEnd: 920, gain: 0.22, pan: 0, delay: 0.34)

        case .lowAmmo:
            spawnVoice(kind: .squareBlip, duration: 0.08, freqStart: 880, freqEnd: 880, gain: 0.18, pan: 0, delay: 0.0)
            spawnVoice(kind: .squareBlip, duration: 0.08, freqStart: 660, freqEnd: 660, gain: 0.18, pan: 0, delay: 0.10)

        case .emptySilo:
            spawnVoice(kind: .squareBlip, duration: 0.11, freqStart: 145, freqEnd: 120, gain: 0.22, pan: 0, delay: 0.0)

        case let .bonusMissileTick(index):
            let freq = min(1320, 440 + Float(index) * 22)
            spawnVoice(kind: .squareBlip, duration: 0.048, freqStart: freq, freqEnd: freq, gain: 0.16, pan: 0, delay: 0.0)

        case let .bonusCityTick(index):
            let freq = min(1240, 520 + Float(index) * 95)
            spawnVoice(kind: .squareBlip, duration: 0.14, freqStart: freq, freqEnd: freq * 1.12, gain: 0.22, pan: 0, delay: 0.0)

        case .bonusCityAwarded:
            let notes: [Float] = [523.25, 659.25, 783.99, 1046.5, 783.99, 1046.5]
            for (idx, freq) in notes.enumerated() {
                spawnVoice(
                    kind: .squareBlip,
                    duration: idx == notes.count - 1 ? 0.24 : 0.085,
                    freqStart: freq,
                    freqEnd: freq,
                    gain: 0.22,
                    pan: 0,
                    delay: Float(idx) * 0.085
                )
            }

        case .gameOverBlast:
            spawnVoice(kind: .explosionRumble, duration: 2.1, freqStart: 135, freqEnd: 20, filterCutoff: 0.18, gain: 0.65, pan: 0, delay: 0.0)
            spawnVoice(kind: .explosionRumble, duration: 1.6, freqStart: 110, freqEnd: 24, filterCutoff: 0.14, gain: 0.50, pan: -0.45, delay: 0.25)
            spawnVoice(kind: .explosionRumble, duration: 1.6, freqStart: 110, freqEnd: 24, filterCutoff: 0.14, gain: 0.50, pan: 0.45, delay: 0.45)

        case .smartBombAlert:
            spawnVoice(kind: .toneSweep, duration: 0.16, freqStart: 1150, freqEnd: 1620, gain: 0.15, pan: 0, delay: 0.0)
        }
    }

    private func spawnVoice(
        kind: VoiceKind,
        duration: Float,
        freqStart: Float,
        freqEnd: Float,
        filterCutoff: Float = 0.2,
        gain: Float,
        pan: Float,
        delay: Float = 0
    ) {
        var slotIndex = voices.firstIndex(where: { $0.kind == .inactive })
        if slotIndex == nil {
            // Steal oldest voice
            slotIndex = voices.indices.max(by: { voices[$0].age < voices[$1].age })
        }
        guard let idx = slotIndex else { return }

        ambientLFSR = stepLFSR(ambientLFSR)
        voices[idx] = SynthVoice(
            kind: kind,
            age: 0,
            duration: max(0.01, duration),
            freqStart: freqStart,
            freqEnd: freqEnd,
            phase: 0,
            filterState: 0,
            filterCutoff: filterCutoff,
            gain: gain,
            pan: max(-1.0, min(1.0, pan)),
            lfsr: max(1, ambientLFSR),
            delay: max(0, delay)
        )
    }

    @inline(__always)
    private func stepLFSR(_ state: UInt32) -> UInt32 {
        let bit = ((state ^ (state >> 5)) & 1)
        let next = (state >> 1) | (bit << 16)
        return next == 0 ? 0x1FFFF : next
    }

    func render(frameCount: Int, leftPtr: UnsafeMutablePointer<Float>, rightPtr: UnsafeMutablePointer<Float>) {
        os_unfair_lock_lock(&lock)

        let sr = sampleRate
        let invSR = 1.0 / sr
        let muted = isMuted
        let master = muted ? 0.0 : masterVolume

        for frame in 0..<frameCount {
            var sumL: Float = 0
            var sumR: Float = 0

            // Render active triggered voices
            for idx in 0..<voices.count {
                if voices[idx].kind == .inactive { continue }

                if voices[idx].delay > 0 {
                    voices[idx].delay -= invSR
                    continue
                }

                voices[idx].age += invSR
                let t = voices[idx].age / voices[idx].duration
                if t >= 1.0 {
                    voices[idx].kind = .inactive
                    continue
                }

                let env = 1.0 - t
                let sample: Float

                switch voices[idx].kind {
                case .inactive:
                    sample = 0

                case .launchNoise:
                    voices[idx].lfsr = stepLFSR(voices[idx].lfsr)
                    let noise = Float(Int32(voices[idx].lfsr & 1) * 2 - 1)
                    let cutoff = voices[idx].filterCutoff * (0.4 + 0.6 * env)
                    voices[idx].filterState += cutoff * (noise - voices[idx].filterState)
                    let envShape = env * env
                    sample = voices[idx].filterState * envShape * voices[idx].gain

                case .explosionRumble:
                    voices[idx].lfsr = stepLFSR(voices[idx].lfsr)
                    let noise = Float(Int32(voices[idx].lfsr & 1) * 2 - 1)
                    let cutoff = voices[idx].filterCutoff * (0.25 + 0.75 * env)
                    voices[idx].filterState += cutoff * (noise - voices[idx].filterState)
                    let subFreq = voices[idx].freqStart + (voices[idx].freqEnd - voices[idx].freqStart) * t
                    voices[idx].phase += subFreq * invSR
                    if voices[idx].phase >= 1.0 { voices[idx].phase -= 1.0 }
                    let subSine = sinf(voices[idx].phase * 2.0 * .pi)
                    let rumble = voices[idx].filterState * 0.75 + subSine * 0.48 * env
                    sample = rumble * powf(env, 0.75) * voices[idx].gain

                case .toneSweep:
                    let freq = voices[idx].freqStart + (voices[idx].freqEnd - voices[idx].freqStart) * t
                    voices[idx].phase += freq * invSR
                    if voices[idx].phase >= 1.0 { voices[idx].phase -= 1.0 }
                    let tri = 1.0 - 4.0 * fabsf(voices[idx].phase - 0.5)
                    sample = tri * env * voices[idx].gain

                case .squareBlip:
                    let freq = voices[idx].freqStart + (voices[idx].freqEnd - voices[idx].freqStart) * t
                    voices[idx].phase += freq * invSR
                    if voices[idx].phase >= 1.0 { voices[idx].phase -= 1.0 }
                    let sq: Float = voices[idx].phase < 0.5 ? 1.0 : -1.0
                    let smoothEnv = min(1.0, t * 18.0) * env
                    sample = sq * smoothEnv * voices[idx].gain
                }

                // Equal-power-ish stereo pan scaled to ±0.75 for natural speaker staging
                let p = voices[idx].pan * 0.75
                let gainL = sqrtf(0.5 * (1.0 - p))
                let gainR = sqrtf(0.5 * (1.0 + p))
                sumL += sample * gainL
                sumR += sample * gainR
            }

            // Ambient Bomber / Satellite oscillating warble
            if flyerActive {
                flyerLfoPhase += 6.2 * invSR
                if flyerLfoPhase >= 1.0 { flyerLfoPhase -= 1.0 }
                let warbleFreq: Float = 185.0 + 75.0 * sinf(flyerLfoPhase * 2.0 * .pi)
                flyerPhase += warbleFreq * invSR
                if flyerPhase >= 1.0 { flyerPhase -= 1.0 }
                let sq: Float = flyerPhase < 0.42 ? 1.0 : -1.0
                let flyerSample = sq * 0.055
                let p = flyerPan * 0.75
                sumL += flyerSample * sqrtf(0.5 * (1.0 - p))
                sumR += flyerSample * sqrtf(0.5 * (1.0 + p))
            }

            // Ambient Smart Bomb high shimmer
            if smartBombActive {
                smartBombLfoPhase += 11.5 * invSR
                if smartBombLfoPhase >= 1.0 { smartBombLfoPhase -= 1.0 }
                let shimmerFreq: Float = 940.0 + 280.0 * sinf(smartBombLfoPhase * 2.0 * .pi)
                smartBombPhase += shimmerFreq * invSR
                if smartBombPhase >= 1.0 { smartBombPhase -= 1.0 }
                let tri = 1.0 - 4.0 * fabsf(smartBombPhase - 0.5)
                let sbSample = tri * 0.04
                let p = smartBombPan * 0.75
                sumL += sbSample * sqrtf(0.5 * (1.0 - p))
                sumR += sbSample * sqrtf(0.5 * (1.0 + p))
            }

            // Soft tanh limiter + master volume
            leftPtr[frame] = tanhf(sumL * master * 1.35)
            rightPtr[frame] = tanhf(sumR * master * 1.35)
        }

        os_unfair_lock_unlock(&lock)
    }
}

public final class AudioEngine {
    private let avEngine = AVAudioEngine()
    private let kernel = AudioSynthKernel()
    private var sourceNode: AVAudioSourceNode?
    private var isStarted = false

    public var isMuted: Bool = false {
        didSet { kernel.setMuted(isMuted) }
    }

    public var volume: Float = 0.8 {
        didSet { kernel.setMasterVolume(volume) }
    }

    public init() {
        setupAudioGraph()
    }

    deinit {
        avEngine.stop()
    }

    private func setupAudioGraph() {
        let outputFormat = avEngine.outputNode.outputFormat(forBus: 0)
        let sampleRate = outputFormat.sampleRate > 0 ? outputFormat.sampleRate : 48_000.0
        kernel.setSampleRate(Float(sampleRate))

        guard let format = AVAudioFormat(
            commonFormat: .pcmFormatFloat32,
            sampleRate: sampleRate,
            channels: 2,
            interleaved: false
        ) else {
            return
        }

        let synthKernel = kernel
        let node = AVAudioSourceNode(format: format) { _, _, frameCount, audioBufferList -> OSStatus in
            let abl = UnsafeMutableAudioBufferListPointer(audioBufferList)
            guard abl.count >= 2,
                  let leftData = abl[0].mData?.assumingMemoryBound(to: Float.self),
                  let rightData = abl[1].mData?.assumingMemoryBound(to: Float.self)
            else {
                return noErr
            }
            synthKernel.render(frameCount: Int(frameCount), leftPtr: leftData, rightPtr: rightData)
            return noErr
        }

        self.sourceNode = node
        avEngine.attach(node)
        avEngine.connect(node, to: avEngine.mainMixerNode, format: format)

        do {
            try avEngine.start()
            isStarted = true
        } catch {
            isStarted = false
        }
    }

    public func ensureStarted() {
        guard !isStarted else { return }
        do {
            try avEngine.start()
            isStarted = true
        } catch {
            // Audio hardware unavailable (e.g. headless test runner)
        }
    }

    public func process(events: [GameSoundEvent], flyerActive: Bool, flyerPan: Float, smartBombActive: Bool, smartBombPan: Float) {
        kernel.updateAmbient(
            flyerActive: flyerActive,
            flyerPan: flyerPan,
            smartBombActive: smartBombActive,
            smartBombPan: smartBombPan
        )
        for event in events {
            kernel.trigger(event)
        }
    }

    public func silenceAmbient() {
        kernel.updateAmbient(flyerActive: false, flyerPan: 0, smartBombActive: false, smartBombPan: 0)
    }
}
