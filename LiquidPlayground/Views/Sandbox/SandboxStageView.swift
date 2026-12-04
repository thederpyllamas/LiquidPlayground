import SwiftUI

/// Selection outline + multi-select badge + direct-manipulation gesture modifier shared across all 3 engines.
struct SelectionRingOverlay: View {
    let element: GlassElement
    @Environment(SandboxStore.self) private var store

    var body: some View {
        let isSelected = store.selectedElementID == element.id
        let isMulti = store.multiSelectedIDs.contains(element.id)
        let isWelded = element.unionGroupID != nil

        ZStack(alignment: .topTrailing) {
            if (isSelected || isMulti) && !store.isZenMode {
                ElementShapeBuilder.shape(for: element, customShapes: store.customShapes)
                    .strokeBorder(
                        isMulti ? Color.mint : Color.white.opacity(0.85),
                        style: StrokeStyle(lineWidth: isMulti ? 2.2 : 1.4, dash: isWelded ? [] : [6, 4])
                    )
                    .padding(-5)
                    .allowsHitTesting(false)
            }

            if (element.isLocked || isWelded) && !store.isZenMode {
                HStack(spacing: 4) {
                    if isWelded {
                        Image(systemName: "link.circle.fill")
                            .foregroundStyle(.cyan)
                    }
                    if element.isLocked {
                        Image(systemName: "lock.fill")
                            .foregroundStyle(.amber)
                    }
                }
                .font(.caption2)
                .padding(4)
                .background(.black.opacity(0.55), in: Capsule())
                .offset(x: 6, y: -6)
                .allowsHitTesting(false)
            }
        }
    }
}

private extension Color {
    static let amber = Color(red: 1.0, green: 0.65, blue: 0.15)
}

struct ElementDirectManipulationModifier: ViewModifier {
    let element: GlassElement
    let canvasSize: CGSize
    let onInspect: () -> Void

    @Environment(SandboxStore.self) private var store
    @Environment(MetalOpticalRenderer.self) private var renderer
    @Environment(LiquidAudioEngine.self) private var audioEngine
    @Environment(HapticsEngine.self) private var hapticsEngine

    @State private var dragStartCenter: CGPoint? = nil
    @State private var pinchStartScale: Double? = nil
    @State private var rotateStartDegrees: Double? = nil

    func body(content: Content) -> some View {
        content
            .onTapGesture(count: 2) {
                store.selectedElementID = element.id
                hapticsEngine.playTap()
                onInspect()
            }
            .onTapGesture(count: 1) {
                if store.isMultiSelectMode {
                    if store.multiSelectedIDs.contains(element.id) {
                        store.multiSelectedIDs.remove(element.id)
                    } else {
                        store.multiSelectedIDs.insert(element.id)
                    }
                } else {
                    store.selectedElementID = element.id
                }
                audioEngine.playTap(for: element.kind, normalizedY: element.normalizedCenter.y)
                hapticsEngine.playTap()
            }
            .onLongPressGesture(minimumDuration: 0.42) {
                store.selectedElementID = element.id
                hapticsEngine.playDetent()
                onInspect()
            }
            .simultaneousGesture(
                DragGesture(minimumDistance: 3)
                    .onChanged { value in
                        guard !element.isLocked else { return }
                        if dragStartCenter == nil {
                            store.commitUndoSnapshot()
                            store.selectedElementID = element.id
                            dragStartCenter = element.screenCenter(in: canvasSize)
                            renderer.activelyDraggedElementID = element.id
                            let normPt = CGPoint(
                                x: (dragStartCenter?.x ?? 0) / max(canvasSize.width, 1),
                                y: (dragStartCenter?.y ?? 0) / max(canvasSize.height, 1)
                            )
                            audioEngine.beginContinuousVoice(
                                normalizedPos: normPt,
                                elementCenter: element.normalizedCenter,
                                elementSize: CGSize(width: 0.35, height: 0.35)
                            )
                            hapticsEngine.beginContinuousDrag()
                        }

                        guard let start = dragStartCenter else { return }
                        let newPt = CGPoint(
                            x: start.x + value.translation.width,
                            y: start.y + value.translation.height
                        )
                        store.updateElement(element.id) { el in
                            el.setScreenCenter(newPt, in: canvasSize)
                            el.velocityX = Double(value.velocity.width / max(canvasSize.width, 1)) * 0.16
                            el.velocityY = Double(value.velocity.height / max(canvasSize.height, 1)) * 0.16
                        }

                        let speedNorm = min(1.0, hypot(value.velocity.width, value.velocity.height) / 1400.0)
                        renderer.activeDragVelocityNorm = speedNorm
                        let curNorm = CGPoint(
                            x: newPt.x / max(canvasSize.width, 1),
                            y: newPt.y / max(canvasSize.height, 1)
                        )
                        audioEngine.updateContinuousVoice(
                            normalizedPos: curNorm,
                            elementCenter: CGPoint(x: 0.5, y: 0.5),
                            elementSize: CGSize(width: 1.0, height: 1.0)
                        )
                        hapticsEngine.updateContinuousDrag(velocityNorm: speedNorm)
                    }
                    .onEnded { _ in
                        dragStartCenter = nil
                        renderer.activelyDraggedElementID = nil
                        renderer.activeDragVelocityNorm = 0
                        audioEngine.endContinuousVoice()
                        hapticsEngine.endContinuousDrag()
                    }
            )
            .simultaneousGesture(
                MagnifyGesture()
                    .onChanged { value in
                        guard !element.isLocked else { return }
                        if pinchStartScale == nil {
                            store.commitUndoSnapshot()
                            store.selectedElementID = element.id
                            pinchStartScale = element.scale
                        }
                        let base = pinchStartScale ?? element.scale
                        let nextScale = min(max(base * value.magnification, 0.35), 3.0)
                        store.updateElement(element.id) { $0.scale = nextScale }
                    }
                    .onEnded { _ in
                        pinchStartScale = nil
                    }
            )
            .simultaneousGesture(
                RotateGesture()
                    .onChanged { value in
                        guard !element.isLocked else { return }
                        if rotateStartDegrees == nil {
                            store.commitUndoSnapshot()
                            store.selectedElementID = element.id
                            rotateStartDegrees = element.rotationDegrees
                        }
                        let base = rotateStartDegrees ?? element.rotationDegrees
                        let nextDeg = base + value.rotation.degrees
                        store.updateElement(element.id) { $0.rotationDegrees = nextDeg }
                        renderer.interactionDetector.checkRotationSnap(
                            elementID: element.id,
                            rotationDegrees: nextDeg,
                            audio: audioEngine,
                            haptics: hapticsEngine
                        )
                    }
                    .onEnded { _ in
                        rotateStartDegrees = nil
                    }
            )
    }
}

/// Unified Optical Stage hosting the shared MTKView backdrop/optical pass + Mode A/B/C layers.
struct SandboxStageView: View {
    let onInspectElement: (UUID) -> Void

    @Environment(SandboxStore.self) private var store
    @Environment(MetalOpticalRenderer.self) private var renderer
    @Namespace private var glassNamespace

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let needsContinuousMetal: Bool = {
                if store.opticalMode != .native { return true }
                if store.backdropSource == .pattern && store.patternConfig.isAnimated && store.patternConfig.isPlaying {
                    return true
                }
                let rippleAge = CACurrentMediaTime() - store.lastRippleTimestamp
                return store.backdropSource == .pattern && store.patternConfig.touchRippleEnabled && rippleAge < 2.5
            }()

            ZStack {
                // Layer 0: Shared Metal MTKView (renders backdropTexture in Native, or full Mercury/Stained Glass)
                MetalStageRepresentableView(
                    renderer: renderer,
                    needsContinuousRedraw: needsContinuousMetal
                )
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture(count: 3) {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.8)) {
                        store.isZenMode.toggle()
                    }
                }
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            if store.backdropSource == .pattern && store.patternConfig.touchRippleEnabled {
                                store.lastRipplePoint = CGPoint(
                                    x: min(max(value.location.x / max(size.width, 1), 0), 1),
                                    y: min(max(value.location.y / max(size.height, 1), 0), 1)
                                )
                                store.lastRippleTimestamp = CACurrentMediaTime()
                                store.isBackdropDirty = true
                            }
                        }
                )

                // Layer 1: Native Liquid Glass OR Synchronized Metal Widget/Selection Overlay
                if store.opticalMode == .native {
                    NativeGlassStageView(
                        canvasSize: size,
                        namespace: glassNamespace,
                        onInspectElement: onInspectElement
                    )
                } else {
                    MetalForegroundOverlayView(
                        canvasSize: size,
                        namespace: glassNamespace,
                        onInspectElement: onInspectElement
                    )
                }

                // Layer 2: Freehand Custom Shape Drawer Overlay
                if store.isDrawingFreehand {
                    FreehandShapeDrawerView()
                        .transition(.opacity)
                }

                // Layer 3: Zen Mode Restore Pill
                if store.isZenMode {
                    ZenModeOverlay()
                }
            }
            .onAppear {
                store.canvasSize = size
                store.isBackdropDirty = true
            }
            .onChange(of: size) { _, newSize in
                store.canvasSize = newSize
                store.isBackdropDirty = true
            }
        }
    }
}
