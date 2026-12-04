import SwiftUI

struct NativeGlassStageView: View {
    let canvasSize: CGSize
    let namespace: Namespace.ID
    let onInspectElement: (UUID) -> Void

    @Environment(SandboxStore.self) private var store

    var body: some View {
        let sorted = store.sortedElements
        let sharedElements = sorted.filter { !$0.separateLayerPlane }
        let separateElements = sorted.filter { $0.separateLayerPlane }

        ZStack {
            // Optional Backlit Gel Color-Mixing content layer behind the native GlassEffectContainer
            if store.nativeConfig.backlitGelMixing {
                ZStack {
                    ForEach(sorted) { element in
                        if element.tintOpacity > 0.02 {
                            let center = element.screenCenter(in: canvasSize)
                            ElementShapeBuilder.shape(for: element, customShapes: store.customShapes)
                                .fill(element.tintColor.swiftUIColor.opacity(store.nativeConfig.backlitGlowOpacity * element.tintOpacity))
                                .frame(
                                    width: element.effectiveSize.width * 1.08,
                                    height: element.effectiveSize.height * 1.08
                                )
                                .rotationEffect(.degrees(element.rotationDegrees))
                                .blur(radius: store.nativeConfig.backlitGlowRadius)
                                .blendMode(.screen)
                                .position(center)
                        }
                    }
                }
                .allowsHitTesting(false)
            }

            // Primary shared GlassEffectContainer where compatible glass shapes melt and coalesce
            GlassEffectContainer(spacing: store.nativeConfig.containerMergeSpacing) {
                ZStack {
                    ForEach(sharedElements) { element in
                        NativeGlassElementItemView(
                            element: element,
                            canvasSize: canvasSize,
                            namespace: namespace,
                            onInspect: { onInspectElement(element.id) }
                        )
                    }
                }
                .frame(width: canvasSize.width, height: canvasSize.height)
            }

            // Optional separate non-merging Z-layer planes
            ForEach(separateElements) { element in
                GlassEffectContainer(spacing: 0) {
                    ZStack {
                        NativeGlassElementItemView(
                            element: element,
                            canvasSize: canvasSize,
                            namespace: namespace,
                            onInspect: { onInspectElement(element.id) }
                        )
                    }
                    .frame(width: canvasSize.width, height: canvasSize.height)
                }
            }
        }
        .frame(width: canvasSize.width, height: canvasSize.height)
    }
}

private struct NativeGlassElementItemView: View {
    let element: GlassElement
    let canvasSize: CGSize
    let namespace: Namespace.ID
    let onInspect: () -> Void

    @Environment(SandboxStore.self) private var store

    var body: some View {
        let shape = ElementShapeBuilder.shape(for: element, customShapes: store.customShapes)
        let center = element.screenCenter(in: canvasSize)
        let isButtonTrio = element.kind == .widget(.buttonTrio)

        ElementInteractiveContentView(
            element: element,
            isNativeMode: true,
            canvasSize: canvasSize,
            namespace: namespace
        )
        .frame(width: element.effectiveSize.width, height: element.effectiveSize.height)
        .modifier(NativeGlassMaterialModifier(
            element: element,
            shape: shape,
            backlitGelActive: store.nativeConfig.backlitGelMixing,
            skipContainerGlass: isButtonTrio
        ))
        .modifier(NativeGlassUnionModifier(
            unionGroupID: element.unionGroupID,
            namespace: namespace
        ))
        .glassEffectID(element.id, in: namespace)
        .glassEffectTransition(store.nativeConfig.transitionMode.swiftUITransition)
        .overlay {
            SelectionRingOverlay(element: element)
        }
        .rotationEffect(.degrees(element.rotationDegrees))
        .position(center)
        .modifier(ElementDirectManipulationModifier(
            element: element,
            canvasSize: canvasSize,
            onInspect: onInspect
        ))
    }
}

private struct NativeGlassMaterialModifier: ViewModifier {
    let element: GlassElement
    let shape: AnyShape
    let backlitGelActive: Bool
    let skipContainerGlass: Bool

    func body(content: Content) -> some View {
        if skipContainerGlass {
            content
        } else {
            content.glassEffect(resolvedGlass(), in: shape)
        }
    }

    private func resolvedGlass() -> Glass {
        var glass: Glass
        switch element.glassVariant {
        case .regular:
            glass = .regular
        case .clear:
            glass = .clear
        case .identity:
            return .identity
        }

        // Backlit Gel Mixing keeps shapes untinted so native mercury coalescence stays intact
        if !backlitGelActive && element.tintOpacity > 0.01 {
            glass = glass.tint(element.tintColor.swiftUIColor.opacity(element.tintOpacity))
        }
        if element.isInteractive {
            glass = glass.interactive()
        }
        return glass
    }
}

private struct NativeGlassUnionModifier: ViewModifier {
    let unionGroupID: String?
    let namespace: Namespace.ID

    func body(content: Content) -> some View {
        if let unionGroupID {
            content.glassEffectUnion(id: unionGroupID, namespace: namespace)
        } else {
            content
        }
    }
}
