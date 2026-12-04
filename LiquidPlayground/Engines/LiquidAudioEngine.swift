import Foundation
import AVFoundation
import Observation

@MainActor
@Observable
final class LiquidAudioEngine {
    nonisolated(unsafe) private let dspState: OpaquePointer
    private var audioEngine: AVAudioEngine?
    private var sourceNode: AVAudioSourceNode?
    private var reverbNode: AVAudioUnitReverb?
    private var delayNode: AVAudioUnitDelay?

    private var currentConfig: AudioConfig = AudioConfig()
    private var isEngineRunning: Bool = false

    init() {
        guard let ptr = lp_dsp_create(48000.0) else {
            fatalError("Failed to allocate LiquidDSPState")
        }
        self.dspState = ptr
    }

    deinit {
        lp_dsp_destroy(dspState)
    }

    func applyConfig(_ config: AudioConfig) {
        let wasEnabled = currentConfig.isEnabled
        let mixChanged = currentConfig.mixWithBackgroundMusic != config.mixWithBackgroundMusic
        currentConfig = config

        lp_dsp_set_params(
            dspState,
            Float(config.masterVolume),
            config.waveform.dspIndex,
            Float(config.fmHarmonicRatio),
            Float(config.pulseWidth),
            Float(config.portamentoMs / 1000.0),
            Float(config.attackMs / 1000.0),
            Float(config.releaseMs / 1000.0),
            Float(config.filterResonance),
            Float(config.filterCutoff)
        )

        reverbNode?.wetDryMix = Float(config.reverbMix * 100.0)
        delayNode?.wetDryMix = Float(config.delayMix * 100.0)

        if !config.isEnabled {
            stopEngine()
            return
        }

        if !wasEnabled || !isEngineRunning || mixChanged {
            configureAudioSession(mixWithOthers: config.mixWithBackgroundMusic)
            startEngineIfNeeded()
        }
    }

    func startEngineIfNeeded() {
        guard currentConfig.isEnabled, !isEngineRunning else { return }

        configureAudioSession(mixWithOthers: currentConfig.mixWithBackgroundMusic)

        let engine = AVAudioEngine()
        let mainMixer = engine.mainMixerNode
        let hwRate = mainMixer.outputFormat(forBus: 0).sampleRate
        let sampleRate = hwRate > 8000 ? hwRate : 48000.0
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2) else { return }

        lp_dsp_set_sample_rate(dspState, format.sampleRate)
        lp_dsp_set_params(
            dspState,
            Float(currentConfig.masterVolume),
            currentConfig.waveform.dspIndex,
            Float(currentConfig.fmHarmonicRatio),
            Float(currentConfig.pulseWidth),
            Float(currentConfig.portamentoMs / 1000.0),
            Float(currentConfig.attackMs / 1000.0),
            Float(currentConfig.releaseMs / 1000.0),
            Float(currentConfig.filterResonance),
            Float(currentConfig.filterCutoff)
        )

        // Capture ONLY raw OpaquePointer inside audio render callback: zero ARC, zero Swift runtime, zero locks
        nonisolated(unsafe) let statePtr = dspState
        let source = AVAudioSourceNode(format: format) { _, _, frameCount, audioBufferList -> OSStatus in
            let abl = UnsafeMutableAudioBufferListPointer(audioBufferList)
            guard let buf0 = abl.first, let leftPtr = buf0.mData?.assumingMemoryBound(to: Float.self) else {
                return noErr
            }
            let rightPtr: UnsafeMutablePointer<Float>? = abl.count > 1
                ? abl[1].mData?.assumingMemoryBound(to: Float.self)
                : nil
            lp_dsp_render_stereo(statePtr, leftPtr, rightPtr, frameCount)
            return noErr
        }

        let delay = AVAudioUnitDelay()
        delay.delayTime = 0.22
        delay.feedback = 28
        delay.lowPassCutoff = 4800
        delay.wetDryMix = Float(currentConfig.delayMix * 100.0)

        let reverb = AVAudioUnitReverb()
        reverb.loadFactoryPreset(.largeHall2)
        reverb.wetDryMix = Float(currentConfig.reverbMix * 100.0)

        engine.attach(source)
        engine.attach(delay)
        engine.attach(reverb)

        engine.connect(source, to: delay, format: format)
        engine.connect(delay, to: reverb, format: format)
        engine.connect(reverb, to: mainMixer, format: format)

        do {
            try engine.start()
            self.audioEngine = engine
            self.sourceNode = source
            self.delayNode = delay
            self.reverbNode = reverb
            self.isEngineRunning = true
        } catch {
            self.isEngineRunning = false
        }
    }

    func stopEngine() {
        lp_dsp_set_continuous_active(dspState, 0)
        audioEngine?.stop()
        audioEngine = nil
        sourceNode = nil
        delayNode = nil
        reverbNode = nil
        isEngineRunning = false
    }

    private func configureAudioSession(mixWithOthers: Bool) {
        let session = AVAudioSession.sharedInstance()
        do {
            let options: AVAudioSession.CategoryOptions = mixWithOthers ? [.mixWithOthers] : []
            try session.setCategory(.ambient, mode: .default, options: options)
            try session.setPreferredIOBufferDuration(0.005)
            try session.setActive(true)
        } catch {
            // Safe fallback if audio session activation fails in Simulator
        }
    }

    // MARK: - Continuous Position-Mapped Drag Synthesizer
    func beginContinuousVoice(normalizedPos: CGPoint, elementCenter: CGPoint, elementSize: CGSize) {
        guard currentConfig.isEnabled else { return }
        startEngineIfNeeded()
        updateContinuousVoice(normalizedPos: normalizedPos, elementCenter: elementCenter, elementSize: elementSize)
        lp_dsp_set_continuous_active(dspState, 1)
    }

    func updateContinuousVoice(normalizedPos: CGPoint, elementCenter: CGPoint, elementSize: CGSize) {
        guard currentConfig.isEnabled else { return }

        let localX = min(max(0.5 + (normalizedPos.x - elementCenter.x) / max(elementSize.width, 0.05), 0.0), 1.0)
        let localY = min(max(0.5 + (normalizedPos.y - elementCenter.y) / max(elementSize.height, 0.05), 0.0), 1.0)
        let radial = min(1.0, hypot(localX - 0.5, localY - 0.5) * 2.0)

        let pitchNorm: Double
        let filterNorm: Double
        switch currentConfig.mappingAxis {
        case .xPitchYFilter:
            pitchNorm = localX
            filterNorm = 1.0 - localY
        case .yPitchXFilter:
            pitchNorm = 1.0 - localY
            filterNorm = localX
        case .radialDistance:
            pitchNorm = radial
            filterNorm = 1.0 - radial * 0.5
        }

        let freq = quantizedFrequency(
            normalizedPitch: pitchNorm,
            scale: currentConfig.scale,
            baseMidi: currentConfig.baseMidiNote,
            octaveSpan: currentConfig.octaveSpan
        )
        let cutoff = 280.0 + pow(filterNorm, 1.6) * max(400.0, currentConfig.filterCutoff * 1.4 - 280.0)
        lp_dsp_update_continuous_targets(dspState, Float(freq), Float(cutoff))
    }

    func endContinuousVoice() {
        lp_dsp_set_continuous_active(dspState, 0)
    }

    // MARK: - Mode-Aware Discrete Event SFX
    func playTap(for kind: ElementKind, normalizedY: Double) {
        guard currentConfig.isEnabled else { return }
        startEngineIfNeeded()

        let baseFreq = quantizedFrequency(
            normalizedPitch: 1.0 - min(max(normalizedY, 0.0), 1.0),
            scale: currentConfig.scale,
            baseMidi: currentConfig.baseMidiNote,
            octaveSpan: currentConfig.octaveSpan
        )

        let event: LPSFXEvent
        switch kind {
        case .shape:
            event = LPSFXEvent(freqHz: Float(baseFreq), endFreqHz: Float(baseFreq * 1.01), durationSec: 0.22, amplitude: 0.55, filterHz: 6200, fmRatio: 2.76, waveform: 5)
        case .badge:
            event = LPSFXEvent(freqHz: Float(baseFreq * 1.25), endFreqHz: Float(baseFreq * 1.25), durationSec: 0.16, amplitude: 0.45, filterHz: 5400, fmRatio: 3.0, waveform: 6)
        case .widget(let widget):
            switch widget {
            case .floatingNavBar:
                event = LPSFXEvent(freqHz: 520, endFreqHz: 780, durationSec: 0.065, amplitude: 0.45, filterHz: 4200, fmRatio: 2.0, waveform: 0)
            case .segmentedScrubber:
                event = LPSFXEvent(freqHz: 880, endFreqHz: 940, durationSec: 0.035, amplitude: 0.34, filterHz: 5000, fmRatio: 2.0, waveform: 1)
            case .expandableFABCluster, .buttonTrio:
                event = LPSFXEvent(freqHz: Float(baseFreq), endFreqHz: Float(baseFreq * 1.12), durationSec: 0.14, amplitude: 0.50, filterHz: 4800, fmRatio: 2.5, waveform: 6)
            case .magnifierLoupe:
                event = LPSFXEvent(freqHz: Float(baseFreq * 1.5), endFreqHz: Float(baseFreq * 1.5), durationSec: 0.28, amplitude: 0.48, filterHz: 7400, fmRatio: 2.76, waveform: 5)
            }
        }
        lp_dsp_push_event(dspState, event)
    }

    func playMergeOrSplit(isMerging: Bool) {
        guard currentConfig.isEnabled else { return }
        startEngineIfNeeded()
        let ev = isMerging
            ? LPSFXEvent(freqHz: 240, endFreqHz: 620, durationSec: 0.13, amplitude: 0.58, filterHz: 3200, fmRatio: 1.5, waveform: 0)
            : LPSFXEvent(freqHz: 560, endFreqHz: 230, durationSec: 0.10, amplitude: 0.46, filterHz: 2800, fmRatio: 1.5, waveform: 0)
        lp_dsp_push_event(dspState, ev)
    }

    func playStainedGlassClink(elementScale: Double, dragVelocity: Double) {
        guard currentConfig.isEnabled else { return }
        startEngineIfNeeded()
        let sizeFactor = 1.35 - min(max(elementScale, 0.4), 2.2) * 0.35
        let baseFreq = Float(1480.0 * sizeFactor + Double.random(in: -90...90))
        let amp = Float(min(0.75, max(0.20, 0.25 + dragVelocity * 0.45)))
        let ev = LPSFXEvent(
            freqHz: baseFreq,
            endFreqHz: baseFreq * 0.995,
            durationSec: 0.24,
            amplitude: amp,
            filterHz: 8500,
            fmRatio: 2.76,
            waveform: 5
        )
        lp_dsp_push_event(dspState, ev)
    }

    func playDetent(stepIndex: Int = 0) {
        guard currentConfig.isEnabled else { return }
        startEngineIfNeeded()
        let norm = Double(abs(stepIndex) % 8) / 8.0
        let f = quantizedFrequency(
            normalizedPitch: norm,
            scale: currentConfig.scale == .continuous ? .majorPentatonic : currentConfig.scale,
            baseMidi: currentConfig.baseMidiNote + 12,
            octaveSpan: 1
        )
        let ev = LPSFXEvent(freqHz: Float(f), endFreqHz: Float(f), durationSec: 0.045, amplitude: 0.32, filterHz: 5200, fmRatio: 2.0, waveform: 1)
        lp_dsp_push_event(dspState, ev)
    }

    func playSpawn() {
        guard currentConfig.isEnabled else { return }
        startEngineIfNeeded()
        lp_dsp_push_event(dspState, LPSFXEvent(freqHz: 330, endFreqHz: 660, durationSec: 0.24, amplitude: 0.48, filterHz: 5800, fmRatio: 2.76, waveform: 5))
    }

    func playDelete() {
        guard currentConfig.isEnabled else { return }
        startEngineIfNeeded()
        lp_dsp_push_event(dspState, LPSFXEvent(freqHz: 480, endFreqHz: 180, durationSec: 0.18, amplitude: 0.42, filterHz: 1800, fmRatio: 1.0, waveform: 7))
    }

    func quantizedFrequency(
        normalizedPitch: Double,
        scale: MusicalScale,
        baseMidi: Int,
        octaveSpan: Int
    ) -> Double {
        let clamped = min(max(normalizedPitch, 0.0), 1.0)
        let spanSemitones = Double(max(1, octaveSpan) * 12)

        let midi: Double
        if scale == .continuous || scale.intervals.isEmpty {
            midi = Double(baseMidi) + clamped * spanSemitones
        } else {
            let intervals = scale.intervals
            let totalSteps = intervals.count * max(1, octaveSpan)
            let stepIdx = min(totalSteps, max(0, Int(round(clamped * Double(totalSteps)))))
            let octaveOffset = (stepIdx / intervals.count) * 12
            let degree = intervals[stepIdx % intervals.count]
            midi = Double(baseMidi + octaveOffset + degree)
        }
        return 440.0 * pow(2.0, (midi - 69.0) / 12.0)
    }
}
