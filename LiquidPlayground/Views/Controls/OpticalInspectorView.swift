import SwiftUI

struct OpticalInspectorView: View {
    @Environment(SandboxStore.self) private var store

    var body: some View {
        @Bindable var bindableStore = store

        VStack(alignment: .leading, spacing: 14) {
            // Element count & A14 performance guardrail
            HStack {
                Label("\(store.elements.count) Elements", systemImage: "square.stack.3d.up")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                if store.showPerformanceWarning {
                    Label("20+ Elements", systemImage: "exclamationmark.triangle.fill")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.orange)
                }
            }

            // Mode-Specific Optical Controls
            switch store.opticalMode {
            case .native:
                nativeControls(bindableStore)
            case .mercury:
                mercuryControls(bindableStore)
            case .stainedGlass:
                stainedControls(bindableStore)
            }

            // Playground Motion Mode
            GroupBox("Playground Motion") {
                VStack(alignment: .leading, spacing: 8) {
                    Toggle("Auto-Float & Collide", isOn: $bindableStore.playgroundMotionEnabled)
                        .font(.caption.weight(.semibold))

                    if store.playgroundMotionEnabled {
                        Picker("Motion Style", selection: $bindableStore.playgroundMotionStyle) {
                            ForEach(PlaygroundMotionStyle.allCases) { style in
                                Text(style.displayName).tag(style)
                            }
                        }
                        .pickerStyle(.segmented)
                    }
                }
            }

            // Quick Scene Tools
            HStack(spacing: 8) {
                Button {
                    store.scatterElements()
                } label: {
                    Label("Scatter", systemImage: "shuffle")
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glass)

                Button(role: .destructive) {
                    store.clearAllElements()
                } label: {
                    Label("Clear", systemImage: "trash")
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glass)
            }
        }
    }

    // MARK: - Engine A: Native Liquid Glass Controls
    @ViewBuilder
    private func nativeControls(_ bindableStore: Bindable<SandboxStore>) -> some View {
        GroupBox("Native Liquid Glass") {
            VStack(alignment: .leading, spacing: 10) {
                sliderRow("Container Merge Radius", value: bindableStore.nativeConfig.containerMergeSpacing, range: 0...120, format: "%.0f pt")

                Toggle("Backlit Gel Color-Mixing", isOn: bindableStore.nativeConfig.backlitGelMixing)
                    .font(.caption.weight(.semibold))

                if store.nativeConfig.backlitGelMixing {
                    sliderRow("Gel Glow Radius", value: bindableStore.nativeConfig.backlitGlowRadius, range: 8...56, format: "%.0f pt")
                    sliderRow("Gel Glow Opacity", value: bindableStore.nativeConfig.backlitGlowOpacity, range: 0.1...1.0, format: "%.0f%%", scale: 100)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("Morphing Transition")
                        .font(.caption.weight(.medium))
                    Picker("Transition", selection: bindableStore.nativeConfig.transitionMode) {
                        ForEach(NativeTransitionMode.allCases) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Divider()

                // Multi-select Union Welding
                VStack(alignment: .leading, spacing: 8) {
                    Toggle("Multi-Select for Union Welding", isOn: Binding(
                        get: { store.isMultiSelectMode },
                        set: { val in
                            store.isMultiSelectMode = val
                            if !val { store.multiSelectedIDs.removeAll() }
                        }
                    ))
                    .font(.caption.weight(.semibold))

                    if store.isMultiSelectMode {
                        HStack(spacing: 8) {
                            Button("Weld (\(store.multiSelectedIDs.count))") {
                                store.weldSelectedElements()
                                store.isMultiSelectMode = false
                                store.multiSelectedIDs.removeAll()
                            }
                            .buttonStyle(.glassProminent)
                            .tint(.cyan)
                            .disabled(store.multiSelectedIDs.count < 2)

                            Button("Unweld") {
                                store.unweldMultiSelected()
                            }
                            .buttonStyle(.glass)
                            .disabled(store.multiSelectedIDs.isEmpty)
                        }
                        .font(.caption.weight(.semibold))
                    }
                }
            }
        }
    }

    // MARK: - Engine B: Metal Colored Mercury Controls
    @ViewBuilder
    private func mercuryControls(_ bindableStore: Bindable<SandboxStore>) -> some View {
        GroupBox("Colored Mercury Shader") {
            VStack(alignment: .leading, spacing: 10) {
                sliderRow("Merge Radius (1/α)", value: bindableStore.mercuryConfig.mergeRadius, range: 2...95, format: "%.0f px")
                sliderRow("Color Swirl Sharpness (β)", value: bindableStore.mercuryConfig.colorSwirlSharpness, range: 0.02...0.50, format: "%.2f")
                sliderRow("Index of Refraction", value: bindableStore.mercuryConfig.indexOfRefraction, range: 1.10...2.42, format: "%.2f")

                iorPresetChips { preset in
                    store.mercuryConfig.indexOfRefraction = preset.value
                }

                sliderRow("Chromatic Dispersion", value: bindableStore.mercuryConfig.chromaticDispersion, range: 0.0...1.0, format: "%.0f%%", scale: 100)
                sliderRow("Bevel Dome Depth", value: bindableStore.mercuryConfig.bevelHeight, range: 8...64, format: "%.0f px")
                sliderRow("Glass Frost / Blur", value: bindableStore.mercuryConfig.glassFrost, range: 0.0...1.0, format: "%.0f%%", scale: 100)

                Toggle("Gyroscope Specular Tilt", isOn: bindableStore.mercuryConfig.gyroscopeLighting)
                    .font(.caption.weight(.semibold))

                if !store.mercuryConfig.gyroscopeLighting {
                    sliderRow("Virtual Light Angle", value: bindableStore.mercuryConfig.manualLightAngleDegrees, range: 0...360, format: "%.0f°")
                }
            }
        }
    }

    // MARK: - Engine C: Metal Stained Glass Controls
    @ViewBuilder
    private func stainedControls(_ bindableStore: Bindable<SandboxStore>) -> some View {
        GroupBox("Stained Glass Double Refraction") {
            VStack(alignment: .leading, spacing: 10) {
                sliderRow("Beer-Lambert Density", value: bindableStore.stainedConfig.opticalDensity, range: 0.1...3.0, format: "%.2f")
                sliderRow("Index of Refraction", value: bindableStore.stainedConfig.indexOfRefraction, range: 1.10...2.42, format: "%.2f")

                iorPresetChips { preset in
                    store.stainedConfig.indexOfRefraction = preset.value
                }

                sliderRow("Chromatic Dispersion", value: bindableStore.stainedConfig.chromaticDispersion, range: 0.0...1.0, format: "%.0f%%", scale: 100)
                sliderRow("Bevel Rim Width", value: bindableStore.stainedConfig.bevelHeight, range: 8...56, format: "%.0f px")
                sliderRow("Shadow & Caustic Glow", value: bindableStore.stainedConfig.shadowCausticIntensity, range: 0.0...1.0, format: "%.0f%%", scale: 100)

                Toggle("Gyroscope Specular Tilt", isOn: bindableStore.stainedConfig.gyroscopeLighting)
                    .font(.caption.weight(.semibold))

                if !store.stainedConfig.gyroscopeLighting {
                    sliderRow("Virtual Light Angle", value: bindableStore.stainedConfig.manualLightAngleDegrees, range: 0...360, format: "%.0f°")
                }

                if let selID = store.selectedElementID {
                    Divider()
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Selected Layer Z-Order")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        HStack(spacing: 6) {
                            Button { store.sendToBack(selID) } label: { Image(systemName: "square.3.layers.3d.bottom.filled") }
                            Button { store.sendBackward(selID) } label: { Image(systemName: "arrow.down") }
                            Button { store.bringForward(selID) } label: { Image(systemName: "arrow.up") }
                            Button { store.bringToFront(selID) } label: { Image(systemName: "square.3.layers.3d.top.filled") }
                        }
                        .buttonStyle(.glass)
                        .font(.caption)
                    }
                }
            }
        }
    }

    private func iorPresetChips(onSelect: @escaping (IORPreset) -> Void) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(IORPreset.allCases) { preset in
                    Button(preset.label) {
                        onSelect(preset)
                    }
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(Color.secondary.opacity(0.15), in: Capsule())
                    .buttonStyle(.plain)
                }
            }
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

struct OpticalInspectorSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                OpticalInspectorView()
                    .padding()
            }
            .navigationTitle("Optical Lab")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationBackgroundInteraction(.enabled(upThrough: .medium))
    }
}
