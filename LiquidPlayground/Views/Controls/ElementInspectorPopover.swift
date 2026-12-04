import SwiftUI

struct ElementInspectorPopover: View {
    let elementID: UUID
    @Environment(SandboxStore.self) private var store
    @Environment(LiquidAudioEngine.self) private var audioEngine
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        if let element = store.elements.first(where: { $0.id == elementID }) {
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        // Quick Actions Row
                        HStack(spacing: 8) {
                            Button {
                                store.duplicateElement(elementID)
                                audioEngine.playSpawn()
                                dismiss()
                            } label: {
                                Label("Duplicate", systemImage: "plus.square.on.square")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.glass)

                            Button {
                                store.toggleLock(elementID)
                            } label: {
                                Label(element.isLocked ? "Unlock" : "Lock", systemImage: element.isLocked ? "lock.open" : "lock")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.glass)

                            Button(role: .destructive) {
                                store.deleteElement(elementID)
                                audioEngine.playDelete()
                                dismiss()
                            } label: {
                                Label("Delete", systemImage: "trash")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.glass)
                        }
                        .font(.caption.weight(.semibold))

                        // Tint & Material
                        GroupBox("Tint & Material") {
                            VStack(alignment: .leading, spacing: 10) {
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 8) {
                                        ForEach(RGBAColor.presets, id: \.name) { preset in
                                            Button {
                                                store.updateElement(elementID) { $0.tintColor = preset.color }
                                            } label: {
                                                Circle()
                                                    .fill(preset.color.swiftUIColor)
                                                    .frame(width: 28, height: 28)
                                                    .overlay(
                                                        Circle().strokeBorder(.white, lineWidth: element.tintColor == preset.color ? 2.2 : 0.6)
                                                    )
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                }

                                ColorPicker("Custom Tint", selection: Binding(
                                    get: { element.tintColor.swiftUIColor },
                                    set: { newCol in
                                        let ui = UIColor(newCol)
                                        var r: CGFloat = 1, g: CGFloat = 1, b: CGFloat = 1, a: CGFloat = 1
                                        ui.getRed(&r, green: &g, blue: &b, alpha: &a)
                                        store.updateElement(elementID) {
                                            $0.tintColor = RGBAColor(r: Double(r), g: Double(g), b: Double(b), a: 1.0)
                                        }
                                    }
                                ), supportsOpacity: false)
                                .font(.caption)

                                sliderRow("Tint Opacity", value: Binding(
                                    get: { element.tintOpacity },
                                    set: { v in store.updateElement(elementID) { $0.tintOpacity = v } }
                                ), range: 0...1, format: "%.0f%%", scale: 100)

                                Picker("Native Glass Variant", selection: Binding(
                                    get: { element.glassVariant },
                                    set: { v in store.updateElement(elementID) { $0.glassVariant = v } }
                                )) {
                                    ForEach(NativeGlassVariant.allCases) { variant in
                                        Text(variant.displayName).tag(variant)
                                    }
                                }
                                .pickerStyle(.segmented)

                                Toggle("Native .interactive() Touch Response", isOn: Binding(
                                    get: { element.isInteractive },
                                    set: { v in store.updateElement(elementID) { $0.isInteractive = v } }
                                ))
                                .font(.caption)

                                Toggle("Separate Layer Plane (Non-Merging)", isOn: Binding(
                                    get: { element.separateLayerPlane },
                                    set: { v in store.updateElement(elementID) { $0.separateLayerPlane = v } }
                                ))
                                .font(.caption)

                                if element.unionGroupID != nil {
                                    Button("Unweld from Union Group") {
                                        store.unweldElement(elementID)
                                    }
                                    .buttonStyle(.glass)
                                    .font(.caption.weight(.semibold))
                                }
                            }
                        }

                        // Geometry & Shape Parameters
                        GroupBox("Transform & Geometry") {
                            VStack(alignment: .leading, spacing: 10) {
                                sliderRow("Scale", value: Binding(
                                    get: { element.scale },
                                    set: { v in store.updateElement(elementID) { $0.scale = v } }
                                ), range: 0.35...3.0, format: "%.2fx")

                                sliderRow("Rotation", value: Binding(
                                    get: { element.rotationDegrees },
                                    set: { v in store.updateElement(elementID) { $0.rotationDegrees = v } }
                                ), range: -180...180, format: "%.0f°")

                                shapeSpecificControls(element: element)
                            }
                        }

                        // Z-Order Controls
                        GroupBox("Layer Depth (Z-Order: \(element.zIndex))") {
                            HStack(spacing: 8) {
                                Button("Back") { store.sendToBack(elementID) }
                                Button("Down") { store.sendBackward(elementID) }
                                Button("Up") { store.bringForward(elementID) }
                                Button("Front") { store.bringToFront(elementID) }
                            }
                            .buttonStyle(.glass)
                            .font(.caption.weight(.semibold))
                        }
                    }
                    .padding()
                }
                .navigationTitle(element.kind.displayName)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Done") { dismiss() }
                    }
                }
            }
            .presentationDetents([.medium, .large])
        } else {
            ContentUnavailableView("Element Removed", systemImage: "sparkles")
        }
    }

    @ViewBuilder
    private func shapeSpecificControls(element: GlassElement) -> some View {
        switch element.kind {
        case .shape(let shape):
            switch shape {
            case .roundedRect:
                sliderRow("Corner Radius", value: Binding(
                    get: { element.shapeParams.cornerRadiusRatio },
                    set: { v in store.updateElement(elementID) { $0.shapeParams.cornerRadiusRatio = v } }
                ), range: 0.04...0.95, format: "%.0f%%", scale: 100)
            case .polygon:
                Stepper("Sides: \(element.shapeParams.polygonSides)", value: Binding(
                    get: { element.shapeParams.polygonSides },
                    set: { v in store.updateElement(elementID) { $0.shapeParams.polygonSides = v } }
                ), in: 3...12)
                .font(.caption)
            case .star:
                Stepper("Points: \(element.shapeParams.starPoints)", value: Binding(
                    get: { element.shapeParams.starPoints },
                    set: { v in store.updateElement(elementID) { $0.shapeParams.starPoints = v } }
                ), in: 3...16)
                .font(.caption)
                sliderRow("Inner Ratio", value: Binding(
                    get: { element.shapeParams.starInnerRatio },
                    set: { v in store.updateElement(elementID) { $0.shapeParams.starInnerRatio = v } }
                ), range: 0.2...0.85, format: "%.2f")
            case .ring:
                sliderRow("Ring Thickness", value: Binding(
                    get: { element.shapeParams.ringThicknessRatio },
                    set: { v in store.updateElement(elementID) { $0.shapeParams.ringThicknessRatio = v } }
                ), range: 0.12...0.70, format: "%.0f%%", scale: 100)
            case .organicBlob:
                Stepper("Lobes: \(element.shapeParams.blobLobes)", value: Binding(
                    get: { element.shapeParams.blobLobes },
                    set: { v in store.updateElement(elementID) { $0.shapeParams.blobLobes = v } }
                ), in: 3...9)
                .font(.caption)
                sliderRow("Waviness", value: Binding(
                    get: { element.shapeParams.blobWaviness },
                    set: { v in store.updateElement(elementID) { $0.shapeParams.blobWaviness = v } }
                ), range: 0.04...0.38, format: "%.2f")
            default:
                EmptyView()
            }

        case .badge(let badge):
            TextField("Badge Text", text: Binding(
                get: { badge.text },
                set: { txt in
                    store.updateElement(elementID) {
                        var updated = badge
                        updated.text = txt
                        $0.kind = .badge(updated)
                    }
                }
            ))
            .textFieldStyle(.roundedBorder)

        case .widget(.floatingNavBar):
            Stepper("Tab Count: \(element.widgetState.navItemCount)", value: Binding(
                get: { element.widgetState.navItemCount },
                set: { v in
                    store.updateElement(elementID) {
                        $0.widgetState.navItemCount = v
                        $0.widgetState.activeTabIndex = min($0.widgetState.activeTabIndex, v - 1)
                        $0.widgetState.continuousTabProgress = Double($0.widgetState.activeTabIndex)
                    }
                }
            ), in: 3...5)
            .font(.caption)

        default:
            EmptyView()
        }
    }

    private func sliderRow(
        _ title: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        format: String,
        scale: Double = 1.0
    ) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(title).font(.caption.weight(.medium))
                Spacer()
                Text(String(format: format, value.wrappedValue * scale))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Slider(value: value, in: range)
        }
    }
}
