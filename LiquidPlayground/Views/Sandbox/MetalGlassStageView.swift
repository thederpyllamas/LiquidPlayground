import SwiftUI
import MetalKit

/// Single unified MTKView shared across all 3 optical modes:
/// - Native Mode: blits backdropTexture cleanly (pauses when still/photo to save battery).
/// - Mercury / Stained Glass Modes: renders full optical Metal shaders at 60 fps.
struct MetalStageRepresentableView: UIViewRepresentable {
    let renderer: MetalOpticalRenderer
    let needsContinuousRedraw: Bool

    func makeCoordinator() -> Coordinator {
        Coordinator(renderer: renderer)
    }

    func makeUIView(context: Context) -> MTKView {
        let view = MTKView(frame: .zero, device: renderer.device)
        view.delegate = context.coordinator
        view.colorPixelFormat = .bgra8Unorm
        view.framebufferOnly = true
        view.preferredFramesPerSecond = 60
        view.clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        view.isOpaque = true
        view.enableSetNeedsDisplay = !needsContinuousRedraw
        view.isPaused = !needsContinuousRedraw
        return view
    }

    func updateUIView(_ uiView: MTKView, context: Context) {
        context.coordinator.renderer = renderer
        uiView.enableSetNeedsDisplay = !needsContinuousRedraw
        uiView.isPaused = !needsContinuousRedraw
        if !needsContinuousRedraw {
            uiView.setNeedsDisplay()
        }
    }

    final class Coordinator: NSObject, MTKViewDelegate {
        var renderer: MetalOpticalRenderer

        init(renderer: MetalOpticalRenderer) {
            self.renderer = renderer
        }

        func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
            MainActor.assumeIsolated {
                renderer.handleDrawableResize(size)
            }
        }

        func draw(in view: MTKView) {
            MainActor.assumeIsolated {
                renderer.draw(in: view)
            }
        }
    }
}

/// Synchronized SwiftUI foreground overlay above Metal Mercury & Stained Glass modes,
/// keeping all widget icons, badge text, selection handles, and direct manipulation 100% live.
struct MetalForegroundOverlayView: View {
    let canvasSize: CGSize
    let namespace: Namespace.ID
    let onInspectElement: (UUID) -> Void

    @Environment(SandboxStore.self) private var store

    var body: some View {
        ZStack {
            ForEach(store.sortedElements) { element in
                let center = element.screenCenter(in: canvasSize)
                ElementInteractiveContentView(
                    element: element,
                    isNativeMode: false,
                    canvasSize: canvasSize,
                    namespace: namespace
                )
                .frame(width: element.effectiveSize.width, height: element.effectiveSize.height)
                .contentShape(ElementShapeBuilder.shape(for: element, customShapes: store.customShapes))
                .overlay {
                    SelectionRingOverlay(element: element)
                }
                .rotationEffect(.degrees(element.rotationDegrees))
                .position(center)
                .modifier(ElementDirectManipulationModifier(
                    element: element,
                    canvasSize: canvasSize,
                    onInspect: { onInspectElement(element.id) }
                ))
            }
        }
        .frame(width: canvasSize.width, height: canvasSize.height)
    }
}
