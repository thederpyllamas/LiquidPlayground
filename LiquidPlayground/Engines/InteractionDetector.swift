import Foundation
import Metal
import MetalKit
import UIKit
import simd

@MainActor
final class InteractionDetector {
    private var previousMergePairs: Set<String> = []
    private var previousOverlapPairs: Set<String> = []
    private var lastClinkTime: CFTimeInterval = 0
    private var lastRotationSnapAngles: [UUID: Int] = [:]

    func reset() {
        previousMergePairs.removeAll()
        previousOverlapPairs.removeAll()
        lastRotationSnapAngles.removeAll()
    }

    func evaluate(
        store: SandboxStore,
        canvasSize: CGSize,
        activelyDraggedID: UUID?,
        dragVelocityNorm: Double,
        audio: LiquidAudioEngine,
        haptics: HapticsEngine
    ) {
        let els = store.elements
        guard els.count >= 2 else {
            previousMergePairs.removeAll()
            previousOverlapPairs.removeAll()
            return
        }

        let mergeThresholdPx: Double = {
            switch store.opticalMode {
            case .native: return max(8.0, store.nativeConfig.containerMergeSpacing)
            case .mercury: return max(8.0, store.mercuryConfig.mergeRadius)
            case .stainedGlass: return 0.0
            }
        }()

        var nextMergePairs: Set<String> = []
        var nextOverlapPairs: Set<String> = []
        let now = CACurrentMediaTime()

        for i in 0..<(els.count - 1) {
            let a = els[i]
            let cA = a.screenCenter(in: canvasSize)
            let rA = min(a.effectiveSize.width, a.effectiveSize.height) * 0.5

            for j in (i + 1)..<els.count {
                let b = els[j]
                let cB = b.screenCenter(in: canvasSize)
                let rB = min(b.effectiveSize.width, b.effectiveSize.height) * 0.5
                let edgeDist = hypot(cA.x - cB.x, cA.y - cB.y) - (rA + rB)
                let key = a.id.uuidString < b.id.uuidString
                    ? "\(a.id.uuidString)|\(b.id.uuidString)"
                    : "\(b.id.uuidString)|\(a.id.uuidString)"

                if store.opticalMode == .stainedGlass {
                    if edgeDist <= 0.0 {
                        nextOverlapPairs.insert(key)
                        if !previousOverlapPairs.contains(key),
                           (activelyDraggedID == a.id || activelyDraggedID == b.id),
                           (now - lastClinkTime) > 0.09 {
                            lastClinkTime = now
                            let avgScale = (a.scale + b.scale) * 0.5
                            audio.playStainedGlassClink(elementScale: avgScale, dragVelocity: dragVelocityNorm)
                            haptics.playStainedGlassEdgeClink(velocityNorm: dragVelocityNorm)
                        }
                    }
                } else {
                    if edgeDist <= mergeThresholdPx {
                        nextMergePairs.insert(key)
                        if !previousMergePairs.contains(key) {
                            audio.playMergeOrSplit(isMerging: true)
                            haptics.playMercuryMergePulse(isMerging: true)
                        }
                    } else if previousMergePairs.contains(key) {
                        audio.playMergeOrSplit(isMerging: false)
                        haptics.playMercuryMergePulse(isMerging: false)
                    }
                }
            }
        }

        previousMergePairs = nextMergePairs
        previousOverlapPairs = nextOverlapPairs
    }

    func checkRotationSnap(
        elementID: UUID,
        rotationDegrees: Double,
        audio: LiquidAudioEngine,
        haptics: HapticsEngine
    ) {
        let bucket = Int(floor(rotationDegrees / 15.0))
        if let prev = lastRotationSnapAngles[elementID], prev != bucket {
            audio.playDetent(stepIndex: bucket)
            haptics.playRotationSnap()
        }
        lastRotationSnapAngles[elementID] = bucket
    }
}
