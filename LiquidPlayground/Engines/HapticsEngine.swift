import Foundation
import CoreHaptics
import UIKit
import Observation

@MainActor
@Observable
final class HapticsEngine {
    private var engine: CHHapticEngine?
    private var continuousPlayer: CHHapticAdvancedPatternPlayer?
    private var isEngineStarted: Bool = false
    private var isContinuousPlaying: Bool = false
    private var config: HapticsConfig = HapticsConfig()

    private let supportsHaptics: Bool = CHHapticEngine.capabilitiesForHardware().supportsHaptics
    private let fallbackImpact = UIImpactFeedbackGenerator(style: .light)
    nonisolated(unsafe) private var foregroundObserver: NSObjectProtocol?

    init() {
        foregroundObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.willEnterForegroundNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.restartEngineIfNeeded()
            }
        }
    }

    deinit {
        if let observer = foregroundObserver {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    func applyConfig(_ newConfig: HapticsConfig) {
        self.config = newConfig
        if !newConfig.isEnabled {
            endContinuousDrag()
            engine?.stop(completionHandler: nil)
            isEngineStarted = false
        } else {
            ensureEngineStarted()
        }
    }

    func ensureEngineStarted() {
        guard config.isEnabled, supportsHaptics else { return }
        if engine == nil {
            do {
                let created = try CHHapticEngine()
                created.playsHapticsOnly = true
                created.stoppedHandler = { [weak self] _ in
                    Task { @MainActor [weak self] in
                        self?.isEngineStarted = false
                        self?.isContinuousPlaying = false
                        self?.continuousPlayer = nil
                    }
                }
                created.resetHandler = { [weak self] in
                    Task { @MainActor [weak self] in
                        self?.isEngineStarted = false
                        self?.isContinuousPlaying = false
                        self?.continuousPlayer = nil
                        self?.restartEngineIfNeeded()
                    }
                }
                self.engine = created
            } catch {
                return
            }
        }

        guard !isEngineStarted, let engine else { return }
        do {
            try engine.start()
            isEngineStarted = true
            prepareContinuousPlayerIfNeeded()
        } catch {
            isEngineStarted = false
        }
    }

    func restartEngineIfNeeded() {
        guard config.isEnabled else { return }
        isEngineStarted = false
        ensureEngineStarted()
    }

    private func prepareContinuousPlayerIfNeeded() {
        guard continuousPlayer == nil, let engine else { return }
        do {
            let continuousEvent = CHHapticEvent(
                eventType: .hapticContinuous,
                parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.0),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: Float(config.globalSharpness))
                ],
                relativeTime: 0,
                duration: 60.0
            )
            let pattern = try CHHapticPattern(events: [continuousEvent], parameters: [])
            let player = try engine.makeAdvancedPlayer(with: pattern)
            player.loopEnabled = true
            self.continuousPlayer = player
        } catch {
            self.continuousPlayer = nil
        }
    }

    // MARK: - Continuous Wet-Glass Drag Texture
    func beginContinuousDrag() {
        guard config.isEnabled, config.continuousDragEnabled, supportsHaptics else { return }
        ensureEngineStarted()
        prepareContinuousPlayerIfNeeded()
        guard let player = continuousPlayer else { return }
        do {
            if !isContinuousPlaying {
                try player.start(atTime: CHHapticTimeImmediate)
                isContinuousPlaying = true
            }
            updateContinuousDrag(velocityNorm: 0.12)
        } catch {
            isContinuousPlaying = false
        }
    }

    func updateContinuousDrag(velocityNorm: Double) {
        guard config.isEnabled, config.continuousDragEnabled, isContinuousPlaying, let player = continuousPlayer else {
            return
        }
        let vel = min(max(velocityNorm, 0.0), 1.0)
        let intensity = Float(config.globalIntensity * (0.08 + 0.36 * vel))
        let sharpness = Float(config.globalSharpness * (0.35 + 0.55 * vel))
        let params = [
            CHHapticDynamicParameter(parameterID: .hapticIntensityControl, value: intensity, relativeTime: 0),
            CHHapticDynamicParameter(parameterID: .hapticSharpnessControl, value: sharpness, relativeTime: 0)
        ]
        try? player.sendParameters(params, atTime: CHHapticTimeImmediate)
    }

    func endContinuousDrag() {
        guard isContinuousPlaying, let player = continuousPlayer else { return }
        try? player.stop(atTime: CHHapticTimeImmediate)
        isContinuousPlaying = false
    }

    // MARK: - Discrete Event Haptics
    func playTap() {
        guard config.isEnabled, config.tapEnabled else { return }
        playTransient(intensity: 0.65, sharpness: 0.72)
    }

    func playDetent() {
        guard config.isEnabled, config.detentsEnabled else { return }
        playTransient(intensity: 0.42, sharpness: 0.85)
    }

    func playRotationSnap() {
        guard config.isEnabled, config.rotationSnapEnabled else { return }
        playTransient(intensity: 0.50, sharpness: 0.90)
    }

    func playMercuryMergePulse(isMerging: Bool) {
        guard config.isEnabled, config.overlapEnabled else { return }
        if !supportsHaptics {
            fallbackImpact.impactOccurred(intensity: CGFloat(config.globalIntensity * 0.7))
            return
        }
        ensureEngineStarted()
        guard let engine else { return }
        let i1 = Float(config.globalIntensity * (isMerging ? 0.55 : 0.75))
        let i2 = Float(config.globalIntensity * (isMerging ? 0.82 : 0.35))
        let sharp = Float(config.globalSharpness * 0.45)

        let e1 = CHHapticEvent(
            eventType: .hapticTransient,
            parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: i1),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: sharp)
            ],
            relativeTime: 0
        )
        let e2 = CHHapticEvent(
            eventType: .hapticTransient,
            parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: i2),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: sharp * 1.2)
            ],
            relativeTime: 0.048
        )
        if let pattern = try? CHHapticPattern(events: [e1, e2], parameters: []),
           let player = try? engine.makePlayer(with: pattern) {
            try? player.start(atTime: CHHapticTimeImmediate)
        }
    }

    func playStainedGlassEdgeClink(velocityNorm: Double) {
        guard config.isEnabled, config.overlapEnabled else { return }
        let boost = 0.50 + 0.50 * min(max(velocityNorm, 0.0), 1.0)
        playTransient(intensity: 0.78 * boost, sharpness: 0.98)
    }

    private func playTransient(intensity: Double, sharpness: Double) {
        let finalIntensity = Float(min(1.0, max(0.05, intensity * config.globalIntensity)))
        let finalSharpness = Float(min(1.0, max(0.05, sharpness * config.globalSharpness)))

        guard supportsHaptics else {
            fallbackImpact.impactOccurred(intensity: CGFloat(finalIntensity))
            return
        }

        ensureEngineStarted()
        guard let engine else { return }

        let event = CHHapticEvent(
            eventType: .hapticTransient,
            parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: finalIntensity),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: finalSharpness)
            ],
            relativeTime: 0
        )
        if let pattern = try? CHHapticPattern(events: [event], parameters: []),
           let player = try? engine.makePlayer(with: pattern) {
            try? player.start(atTime: CHHapticTimeImmediate)
        }
    }
}
