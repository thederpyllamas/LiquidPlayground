import SwiftUI

/// Renders foreground content and interactive controls for every element & fidget widget.
/// In Native mode, widgets leverage official `.glassEffect`, `.glassEffectID`, and `.buttonStyle(.glass)`.
/// In Metal modes, Metal draws the physical refracting glass while crisp icons/labels & scrubbing stay overlaid.
struct ElementInteractiveContentView: View {
    let element: GlassElement
    let isNativeMode: Bool
    let canvasSize: CGSize
    let namespace: Namespace.ID

    @Environment(SandboxStore.self) private var store
    @Environment(LiquidAudioEngine.self) private var audioEngine
    @Environment(HapticsEngine.self) private var hapticsEngine

    var body: some View {
        switch element.kind {
        case .shape:
            Color.clear
                .frame(width: element.effectiveSize.width, height: element.effectiveSize.height)
                .contentShape(ElementShapeBuilder.shape(for: element, customShapes: store.customShapes))

        case .badge(let badge):
            HStack(spacing: 6) {
                if badge.showsSymbol {
                    Image(systemName: badge.symbolName)
                        .font(.system(size: 16 * element.scale, weight: .semibold))
                }
                if badge.showsText && !badge.text.isEmpty {
                    Text(badge.text)
                        .font(.system(size: 15 * element.scale, weight: .semibold, design: .rounded))
                        .lineLimit(1)
                }
            }
            .foregroundStyle(.white.opacity(0.95))
            .shadow(color: .black.opacity(0.25), radius: 3, y: 1)
            .frame(width: element.effectiveSize.width, height: element.effectiveSize.height)

        case .widget(let widget):
            switch widget {
            case .floatingNavBar:
                FloatingNavBarWidgetView(element: element, isNativeMode: isNativeMode, namespace: namespace)
            case .segmentedScrubber:
                SegmentedScrubberWidgetView(element: element, isNativeMode: isNativeMode, namespace: namespace)
            case .expandableFABCluster:
                ExpandableFABClusterWidgetView(element: element, isNativeMode: isNativeMode, namespace: namespace)
            case .magnifierLoupe:
                MagnifierLoupeWidgetView(element: element)
            case .buttonTrio:
                ButtonTrioWidgetView(element: element, isNativeMode: isNativeMode)
            }
        }
    }
}

// MARK: - 1. Floating Glass Navigation / Tab Bar
struct FloatingNavBarWidgetView: View {
    let element: GlassElement
    let isNativeMode: Bool
    let namespace: Namespace.ID

    @Environment(SandboxStore.self) private var store
    @Environment(LiquidAudioEngine.self) private var audioEngine
    @Environment(HapticsEngine.self) private var hapticsEngine

    @State private var lastDetentIndex: Int = -1
    @State private var isScrubbing: Bool = false

    var body: some View {
        let count = max(3, min(5, element.widgetState.navItemCount))
        let w = element.effectiveSize.width
        let h = element.effectiveSize.height
        let tabW = w / CGFloat(count)
        let progress = element.widgetState.continuousTabProgress
        let pillOffsetX = (CGFloat(progress) + 0.5) * tabW - w * 0.5

        ZStack {
            if isNativeMode {
                // Sliding liquid highlight lens inside Native GlassEffectContainer
                Capsule()
                    .fill(.clear)
                    .frame(width: tabW * 0.86, height: h * 0.80)
                    .glassEffect(.regular.tint(element.tintColor.swiftUIColor.opacity(0.45)).interactive(), in: Capsule())
                    .glassEffectID("navLens-\(element.id.uuidString)", in: namespace)
                    .offset(x: pillOffsetX)
            }

            HStack(spacing: 0) {
                ForEach(0..<count, id: \.self) { idx in
                    let isSelected = Int(round(progress)) == idx
                    VStack(spacing: 2) {
                        Image(systemName: element.widgetState.navIcons[idx % element.widgetState.navIcons.count])
                            .font(.system(size: 16 * element.scale, weight: isSelected ? .bold : .medium))
                        Text(element.widgetState.navLabels[idx % element.widgetState.navLabels.count])
                            .font(.system(size: 9.5 * element.scale, weight: .semibold, design: .rounded))
                    }
                    .foregroundStyle(isSelected ? .white : .white.opacity(0.68))
                    .frame(width: tabW, height: h)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        withAnimation(.spring(response: 0.34, dampingFraction: 0.72)) {
                            store.updateElement(element.id) {
                                $0.widgetState.activeTabIndex = idx
                                $0.widgetState.continuousTabProgress = Double(idx)
                            }
                        }
                        audioEngine.playTap(for: element.kind, normalizedY: Double(idx) / Double(max(1, count - 1)))
                        hapticsEngine.playDetent()
                    }
                }
            }
        }
        .frame(width: w, height: h)
        .contentShape(Capsule())
        .highPriorityGesture(
            DragGesture(minimumDistance: 2)
                .onChanged { value in
                    let localX = min(max(value.location.x, 0), w)
                    let continuous = (localX / w) * CGFloat(count) - 0.5
                    let clamped = min(max(Double(continuous), 0.0), Double(count - 1))
                    let roundedIdx = Int(round(clamped))

                    if !isScrubbing {
                        isScrubbing = true
                        audioEngine.beginContinuousVoice(
                            normalizedPos: CGPoint(x: localX / w, y: 0.5),
                            elementCenter: CGPoint(x: 0.5, y: 0.5),
                            elementSize: CGSize(width: 1.0, height: 1.0)
                        )
                        hapticsEngine.beginContinuousDrag()
                    } else {
                        audioEngine.updateContinuousVoice(
                            normalizedPos: CGPoint(x: localX / w, y: 0.5),
                            elementCenter: CGPoint(x: 0.5, y: 0.5),
                            elementSize: CGSize(width: 1.0, height: 1.0)
                        )
                        hapticsEngine.updateContinuousDrag(velocityNorm: min(1.0, abs(value.velocity.width) / 900.0))
                    }

                    if roundedIdx != lastDetentIndex {
                        lastDetentIndex = roundedIdx
                        hapticsEngine.playDetent()
                        audioEngine.playDetent(stepIndex: roundedIdx)
                    }

                    store.updateElement(element.id) {
                        $0.widgetState.continuousTabProgress = clamped
                        $0.widgetState.activeTabIndex = roundedIdx
                    }
                }
                .onEnded { _ in
                    isScrubbing = false
                    audioEngine.endContinuousVoice()
                    hapticsEngine.endContinuousDrag()
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.7)) {
                        store.updateElement(element.id) {
                            let snapped = Int(round($0.widgetState.continuousTabProgress))
                            $0.widgetState.activeTabIndex = snapped
                            $0.widgetState.continuousTabProgress = Double(snapped)
                        }
                    }
                }
        )
    }
}

// MARK: - 2. Liquid Glass Segmented Scrubber & Slider
struct SegmentedScrubberWidgetView: View {
    let element: GlassElement
    let isNativeMode: Bool
    let namespace: Namespace.ID

    @Environment(SandboxStore.self) private var store
    @Environment(LiquidAudioEngine.self) private var audioEngine
    @Environment(HapticsEngine.self) private var hapticsEngine

    @State private var isDraggingSlider = false
    @State private var lastBucket = -1

    var body: some View {
        let w = element.effectiveSize.width
        let h = element.effectiveSize.height
        let val = element.widgetState.sliderValue
        let thumbW: CGFloat = 52 * element.scale
        let trackTravel = max(20, w - thumbW - 14)
        let thumbX = (CGFloat(val) - 0.5) * trackTravel

        VStack(spacing: 6) {
            ZStack {
                Capsule()
                    .fill(.white.opacity(0.14))
                    .frame(width: w - 16, height: 8 * element.scale)

                Capsule()
                    .fill(element.tintColor.swiftUIColor.opacity(0.85))
                    .frame(width: max(8, (w - 16) * CGFloat(val)), height: 8 * element.scale)
                    .frame(width: w - 16, alignment: .leading)

                Group {
                    if isNativeMode {
                        Capsule()
                            .fill(.clear)
                            .frame(width: thumbW, height: 30 * element.scale)
                            .glassEffect(.regular.tint(.white.opacity(0.2)).interactive(), in: Capsule())
                    } else {
                        Capsule()
                            .strokeBorder(.white.opacity(0.45), lineWidth: 1)
                            .frame(width: thumbW, height: 30 * element.scale)
                    }
                }
                .offset(x: thumbX)
            }
            .frame(height: 36 * element.scale)
            .contentShape(Rectangle())
            .highPriorityGesture(
                DragGesture(minimumDistance: 1)
                    .onChanged { value in
                        let newVal = min(max(Double(value.location.x / max(w, 1)), 0.0), 1.0)
                        if !isDraggingSlider {
                            isDraggingSlider = true
                            audioEngine.beginContinuousVoice(
                                normalizedPos: CGPoint(x: newVal, y: 0.4),
                                elementCenter: CGPoint(x: 0.5, y: 0.5),
                                elementSize: CGSize(width: 1.0, height: 1.0)
                            )
                            hapticsEngine.beginContinuousDrag()
                        } else {
                            audioEngine.updateContinuousVoice(
                                normalizedPos: CGPoint(x: newVal, y: 0.4),
                                elementCenter: CGPoint(x: 0.5, y: 0.5),
                                elementSize: CGSize(width: 1.0, height: 1.0)
                            )
                            hapticsEngine.updateContinuousDrag(velocityNorm: min(1.0, abs(value.velocity.width) / 900.0))
                        }

                        let bucket = Int(newVal * 10)
                        if bucket != lastBucket {
                            lastBucket = bucket
                            hapticsEngine.playDetent()
                        }
                        store.updateElement(element.id) { $0.widgetState.sliderValue = newVal }
                    }
                    .onEnded { _ in
                        isDraggingSlider = false
                        audioEngine.endContinuousVoice()
                        hapticsEngine.endContinuousDrag()
                    }
            )

            HStack(spacing: 4) {
                ForEach(Array(element.widgetState.segmentLabels.enumerated()), id: \.offset) { idx, label in
                    let active = element.widgetState.activeSegment == idx
                    Text(label)
                        .font(.system(size: 10.5 * element.scale, weight: active ? .bold : .medium, design: .rounded))
                        .foregroundStyle(active ? .white : .white.opacity(0.65))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 3)
                        .background(active ? Color.white.opacity(0.22) : Color.clear, in: Capsule())
                        .onTapGesture {
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.72)) {
                                store.updateElement(element.id) { $0.widgetState.activeSegment = idx }
                            }
                            audioEngine.playDetent(stepIndex: idx)
                            hapticsEngine.playDetent()
                        }
                }
            }
        }
        .frame(width: w, height: h)
    }
}

// MARK: - 3. Expandable Morphing FAB Cluster
struct ExpandableFABClusterWidgetView: View {
    let element: GlassElement
    let isNativeMode: Bool
    let namespace: Namespace.ID

    @Environment(SandboxStore.self) private var store
    @Environment(LiquidAudioEngine.self) private var audioEngine
    @Environment(HapticsEngine.self) private var hapticsEngine

    var body: some View {
        let size = element.effectiveSize.width
        let radius: CGFloat = 78 * element.scale
        let isExpanded = element.widgetState.isExpanded

        ZStack {
            if isExpanded {
                ForEach(0..<4, id: \.self) { idx in
                    let angle = Double(idx) * (.pi * 0.5) - .pi * 0.25
                    let dx = cos(angle) * radius
                    let dy = sin(angle) * radius
                    let icon = element.widgetState.fabSatelliteIcons[idx % element.widgetState.fabSatelliteIcons.count]

                    Button {
                        audioEngine.playTap(for: element.kind, normalizedY: Double(idx) * 0.25)
                        hapticsEngine.playTap()
                    } label: {
                        Image(systemName: icon)
                            .font(.system(size: 17 * element.scale, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: size * 0.70, height: size * 0.70)
                    }
                    .modifier(ConditionalNativeGlassModifier(
                        enabled: isNativeMode,
                        tint: element.tintColor.swiftUIColor.opacity(element.tintOpacity),
                        id: "fab-sat-\(element.id)-\(idx)",
                        namespace: namespace,
                        transition: store.nativeConfig.transitionMode.swiftUITransition
                    ))
                    .offset(x: dx, y: dy)
                }
            }

            Button {
                withAnimation(.spring(response: 0.38, dampingFraction: 0.68)) {
                    store.updateElement(element.id) {
                        $0.widgetState.isExpanded.toggle()
                        if !isNativeMode {
                            // Animated smoothly in stepPhysics too
                        } else {
                            $0.widgetState.expandProgress = $0.widgetState.isExpanded ? 1.0 : 0.0
                        }
                    }
                }
                audioEngine.playTap(for: element.kind, normalizedY: 0.5)
                hapticsEngine.playTap()
            } label: {
                Image(systemName: isExpanded ? "xmark" : "plus")
                    .font(.system(size: 22 * element.scale, weight: .bold))
                    .foregroundStyle(.white)
                    .rotationEffect(.degrees(isExpanded ? 90 : 0))
                    .frame(width: size, height: size)
            }
            .buttonStyle(.plain)
        }
    }
}

private struct ConditionalNativeGlassModifier: ViewModifier {
    let enabled: Bool
    let tint: Color
    let id: String
    let namespace: Namespace.ID
    let transition: GlassEffectTransition

    func body(content: Content) -> some View {
        if enabled {
            content
                .glassEffect(.regular.tint(tint).interactive(), in: Circle())
                .glassEffectID(id, in: namespace)
                .glassEffectTransition(transition)
        } else {
            content
        }
    }
}

// MARK: - 4. Glass Magnifier / Loupe Lens
struct MagnifierLoupeWidgetView: View {
    let element: GlassElement

    var body: some View {
        let size = element.effectiveSize.width
        ZStack {
            Circle()
                .strokeBorder(.white.opacity(0.32), lineWidth: 1.2)
            Circle()
                .strokeBorder(.white.opacity(0.14), lineWidth: 0.6)
                .padding(8 * element.scale)
            Image(systemName: "plus")
                .font(.system(size: 11 * element.scale, weight: .ultraLight))
                .foregroundStyle(.white.opacity(0.45))
        }
        .frame(width: size, height: size)
        .allowsHitTesting(false)
    }
}

// MARK: - 5. Glass Button Trio (.buttonStyle(.glass) & .glassProminent)
struct ButtonTrioWidgetView: View {
    let element: GlassElement
    let isNativeMode: Bool

    @Environment(SandboxStore.self) private var store
    @Environment(LiquidAudioEngine.self) private var audioEngine
    @Environment(HapticsEngine.self) private var hapticsEngine

    var body: some View {
        let w = element.effectiveSize.width
        let h = element.effectiveSize.height
        let labels = element.widgetState.buttonLabels

        HStack(spacing: 8) {
            ForEach(0..<3, id: \.self) { idx in
                let isProminent = (element.widgetState.activeButtonIndex ?? 1) == idx
                let title = labels[idx % labels.count]

                if isNativeMode {
                    if isProminent {
                        Button(title) {
                            triggerButton(idx)
                        }
                        .font(.system(size: 13 * element.scale, weight: .semibold, design: .rounded))
                        .buttonStyle(.glassProminent)
                        .tint(element.tintColor.swiftUIColor)
                    } else {
                        Button(title) {
                            triggerButton(idx)
                        }
                        .font(.system(size: 13 * element.scale, weight: .semibold, design: .rounded))
                        .buttonStyle(.glass)
                    }
                } else {
                    Button {
                        triggerButton(idx)
                    } label: {
                        Text(title)
                            .font(.system(size: 13 * element.scale, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.horizontal, 6)
        .frame(width: w, height: h)
    }

    private func triggerButton(_ idx: Int) {
        withAnimation(.spring(response: 0.28, dampingFraction: 0.7)) {
            store.updateElement(element.id) { $0.widgetState.activeButtonIndex = idx }
        }
        audioEngine.playTap(for: element.kind, normalizedY: Double(idx) * 0.35)
        hapticsEngine.playTap()
    }
}
