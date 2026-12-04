import Foundation
import CoreMotion
import simd

@MainActor
final class MotionLightManager {
    private let motionManager = CMMotionManager()
    private var isGyroActive: Bool = false
    private var smoothedDir = SIMD3<Float>(0.38, -0.45, 0.80)

    func update(gyroEnabled: Bool, manualAngleDegrees: Double) -> SIMD3<Float> {
        if !gyroEnabled || !motionManager.isDeviceMotionAvailable {
            stopGyroIfNeeded()
            let rad = Float(manualAngleDegrees * .pi / 180.0)
            return simd_normalize(SIMD3<Float>(cos(rad) * 0.65, -sin(rad) * 0.65, 0.78))
        }

        startGyroIfNeeded()
        if let attitude = motionManager.deviceMotion?.attitude {
            // Map pitch/roll tilt to subtle specular light vector
            let lx = Float(sin(attitude.roll) * 0.9)
            let ly = Float(-sin(attitude.pitch - 0.55) * 0.9)
            let raw = simd_normalize(SIMD3<Float>(lx, ly, 0.85))
            smoothedDir = simd_normalize(smoothedDir * 0.86 + raw * 0.14)
        }
        return smoothedDir
    }

    func stopGyroIfNeeded() {
        guard isGyroActive else { return }
        motionManager.stopDeviceMotionUpdates()
        isGyroActive = false
    }

    private func startGyroIfNeeded() {
        guard !isGyroActive, motionManager.isDeviceMotionAvailable else { return }
        motionManager.deviceMotionUpdateInterval = 1.0 / 60.0
        motionManager.startDeviceMotionUpdates()
        isGyroActive = true
    }
}
