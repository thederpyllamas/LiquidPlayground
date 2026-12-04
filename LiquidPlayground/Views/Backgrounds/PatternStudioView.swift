import SwiftUI

struct PatternStudioView: View {
    @Environment(SandboxStore.self) private var store
    @Environment(PersistenceManager.self) private var persistence

    @State private var presetNameInput: String = ""
    @State private var showSavePresetAlert: Bool = false

    var body: some View {
        @Bindable var bindableStore = store

        VStack(alignment: .leading, spacing: 18) {
            // Animated vs Still Mode + Quick Randomizer
            GroupBox {
                VStack(spacing: 12) {
                    Picker("Playback Mode", selection: Binding(
                        get: { store.patternConfig.isAnimated },
                        set: { val in
                            store.patternConfig.isAnimated = val
                            store.isBackdropDirty = true
                        }
                    )) {
                        Text("Animated").tag(true)
                        Text("Still").tag(false)
                    }
                    .pickerStyle(.segmented)

                    if store.patternConfig.isAnimated {
                        HStack {
                            Button {
                                store.patternConfig.isPlaying.toggle()
                                store.isBackdropDirty = true
                            } label: {
                                Label(
                                    store.patternConfig.isPlaying ? "Pause" : "Play",
                                    systemImage: store.patternConfig.isPlaying ? "pause.fill" : "play.fill"
                                )
                            }
                            .buttonStyle(.glass)

                            Spacer()

                            Button {
                                randomizePattern()
                            } label: {
                                Label("Randomize", systemImage: "dice.fill")
                            }
                            .buttonStyle(.glassProminent)
                            .tint(.cyan)
                        }
                    } else {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("Frozen Phase Offset")
                                    .font(.caption.weight(.medium))
                                Spacer()
                                Text(String(format: "%.2f", store.patternConfig.scrubPhase))
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                            Slider(value: Binding(
                                get: { store.patternConfig.scrubPhase },
                                set: {
                                    store.patternConfig.scrubPhase = $0
                                    store.isBackdropDirty = true
                                }
                            ), in: 0...1)
                        }
                    }
                }
            } label: {
                Label("Mode & Seed", systemImage: "sparkles")
            }

            // 11 Procedural Generators Grid
            VStack(alignment: .leading, spacing: 8) {
                Text("Pattern Generator (11 Styles)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 112), spacing: 8)], spacing: 8) {
                    ForEach(PatternGenerator.allCases) { gen in
                        let selected = store.patternConfig.generator == gen
                        Button {
                            store.patternConfig.generator = gen
                            store.backdropSource = .pattern
                            store.isBackdropDirty = true
                        } label: {
                            VStack(spacing: 6) {
                                Image(systemName: gen.symbolName)
                                    .font(.title3)
                                Text(gen.displayName)
                                    .font(.caption2.weight(.semibold))
                                    .lineLimit(2)
                                    .multilineTextAlignment(.center)
                            }
                            .frame(maxWidth: .infinity, minHeight: 62)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 6)
                            .background(selected ? Color.cyan.opacity(0.28) : Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .strokeBorder(selected ? Color.cyan : Color.white.opacity(0.12), lineWidth: selected ? 1.5 : 0.8)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            // Geometry Parameters
            GroupBox("Geometry") {
                VStack(spacing: 10) {
                    patternSlider("Tile Scale", value: $bindableStore.patternConfig.tileScale, range: 0.3...3.0, format: "%.2fx")
                    patternSlider("Stroke Width", value: $bindableStore.patternConfig.strokeWidth, range: 0.02...0.80, format: "%.2f")
                    patternSlider("Density", value: $bindableStore.patternConfig.density, range: 0.1...1.0, format: "%.2f")
                    patternSlider("Rotation", value: $bindableStore.patternConfig.rotationDegrees, range: -180...180, format: "%.0f°")
                    Stepper(
                        "Symmetry Fold: \(store.patternConfig.symmetryFold)",
                        value: Binding(
                            get: { store.patternConfig.symmetryFold },
                            set: {
                                store.patternConfig.symmetryFold = $0
                                store.isBackdropDirty = true
                            }
                        ),
                        in: 3...16
                    )
                    .font(.caption.weight(.medium))
                    patternSlider("Warp Amplitude", value: $bindableStore.patternConfig.warpAmplitude, range: 0.0...1.0, format: "%.2f")
                    patternSlider("Warp Frequency", value: $bindableStore.patternConfig.warpFrequency, range: 0.5...6.0, format: "%.1f")
                    patternSlider("Corner Softness / Glow", value: $bindableStore.patternConfig.cornerSoftness, range: 0.0...1.0, format: "%.2f")
                }
            }

            // Color & OLED Controls
            GroupBox("Palette & OLED") {
                VStack(alignment: .leading, spacing: 12) {
                    Toggle("Pure Black (#000000) OLED Background", isOn: Binding(
                        get: { store.patternConfig.pureBlackOLED },
                        set: {
                            store.patternConfig.pureBlackOLED = $0
                            store.isBackdropDirty = true
                        }
                    ))
                    .font(.subheadline.weight(.medium))

                    // Curated Palette Presets
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(PatternPalettePreset.all) { preset in
                                Button {
                                    store.patternConfig.palette = preset.colors
                                    store.patternConfig.pureBlackOLED = preset.pureBlackOLED
                                    store.isBackdropDirty = true
                                } label: {
                                    HStack(spacing: 4) {
                                        HStack(spacing: 2) {
                                            ForEach(Array(preset.colors.prefix(4).enumerated()), id: \.offset) { _, c in
                                                Circle().fill(c.swiftUIColor).frame(width: 10, height: 10)
                                            }
                                        }
                                        Text(preset.name)
                                            .font(.caption2.weight(.semibold))
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(.white.opacity(0.10), in: Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    // Editable 2-6 color stops
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Color Stops (\(store.patternConfig.palette.count)/6)")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Spacer()
                            if store.patternConfig.palette.count < 6 {
                                Button {
                                    store.patternConfig.palette.append(.cyan)
                                    store.isBackdropDirty = true
                                } label: {
                                    Label("Add Stop", systemImage: "plus.circle")
                                        .font(.caption)
                                }
                            }
                        }

                        ForEach(Array(store.patternConfig.palette.enumerated()), id: \.offset) { idx, stop in
                            HStack {
                                ColorPicker(
                                    "Stop \(idx + 1)",
                                    selection: Binding(
                                        get: { stop.swiftUIColor },
                                        set: { newCol in
                                            store.patternConfig.palette[idx] = rgbaFromColor(newCol)
                                            store.isBackdropDirty = true
                                        }
                                    ),
                                    supportsOpacity: false
                                )
                                .font(.caption)

                                if store.patternConfig.palette.count > 2 {
                                    Button(role: .destructive) {
                                        store.patternConfig.palette.remove(at: idx)
                                        store.isBackdropDirty = true
                                    } label: {
                                        Image(systemName: "minus.circle.fill")
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }

                    patternSlider("Brightness", value: $bindableStore.patternConfig.brightness, range: 0.2...1.6, format: "%.2f")
                    patternSlider("Contrast", value: $bindableStore.patternConfig.contrast, range: 0.5...2.0, format: "%.2f")
                    patternSlider("Saturation", value: $bindableStore.patternConfig.saturation, range: 0.0...2.0, format: "%.2f")
                }
            }

            // Animation Controls
            if store.patternConfig.isAnimated {
                GroupBox("Animation") {
                    VStack(spacing: 10) {
                        patternSlider("Speed", value: $bindableStore.patternConfig.speed, range: 0.1...4.0, format: "%.2fx")
                        patternSlider("Flow Angle", value: $bindableStore.patternConfig.flowAngleDegrees, range: 0...360, format: "%.0f°")

                        Picker("Motion Style", selection: Binding(
                            get: { store.patternConfig.motionStyle },
                            set: {
                                store.patternConfig.motionStyle = $0
                                store.isBackdropDirty = true
                            }
                        )) {
                            ForEach(PatternMotionStyle.allCases) { style in
                                Text(style.displayName).tag(style)
                            }
                        }
                        .pickerStyle(.segmented)

                        Toggle("Touch-Reactive Canvas Ripples", isOn: Binding(
                            get: { store.patternConfig.touchRippleEnabled },
                            set: { store.patternConfig.touchRippleEnabled = $0 }
                        ))
                        .font(.caption.weight(.medium))
                    }
                }
            }

            // Saved Pattern Presets
            GroupBox("Pattern Presets") {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Button {
                            presetNameInput = store.patternConfig.generator.displayName
                            showSavePresetAlert = true
                        } label: {
                            Label("Save Current Pattern", systemImage: "square.and.arrow.down")
                                .font(.caption.weight(.semibold))
                        }
                        .buttonStyle(.glass)
                        Spacer()
                    }

                    if store.savedPatternPresets.isEmpty {
                        Text("No saved custom patterns yet.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(store.savedPatternPresets) { preset in
                            HStack {
                                Button(preset.name) {
                                    store.patternConfig = preset.config
                                    store.backdropSource = .pattern
                                    store.isBackdropDirty = true
                                }
                                .font(.subheadline)
                                Spacer()
                                Button(role: .destructive) {
                                    store.savedPatternPresets.removeAll { $0.id == preset.id }
                                    persistence.savePatternPresets(store.savedPatternPresets)
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.caption)
                                }
                            }
                        }
                    }
                }
            }
        }
        .alert("Save Pattern Preset", isPresented: $showSavePresetAlert) {
            TextField("Preset Name", text: $presetNameInput)
            Button("Save") {
                let name = presetNameInput.trimmingCharacters(in: .whitespacesAndNewlines)
                let finalName = name.isEmpty ? "Pattern #\(store.savedPatternPresets.count + 1)" : name
                store.savedPatternPresets.append(NamedPatternPreset(name: finalName, config: store.patternConfig))
                persistence.savePatternPresets(store.savedPatternPresets)
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func patternSlider(
        _ title: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        format: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(title).font(.caption.weight(.medium))
                Spacer()
                Text(String(format: format, value.wrappedValue))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Slider(value: Binding(
                get: { value.wrappedValue },
                set: {
                    value.wrappedValue = $0
                    store.isBackdropDirty = true
                }
            ), in: range)
        }
    }

    private func randomizePattern() {
        store.patternConfig.generator = PatternGenerator.allCases.randomElement() ?? .refractionGrid
        store.patternConfig.seed = UInt32.random(in: 1...99999)
        store.patternConfig.tileScale = Double.random(in: 0.65...1.95)
        store.patternConfig.rotationDegrees = Double.random(in: -90...90)
        store.patternConfig.symmetryFold = Int.random(in: 4...12)
        if let preset = PatternPalettePreset.all.randomElement() {
            store.patternConfig.palette = preset.colors
            store.patternConfig.pureBlackOLED = preset.pureBlackOLED
        }
        store.backdropSource = .pattern
        store.isBackdropDirty = true
    }

    private func rgbaFromColor(_ color: Color) -> RGBAColor {
        let ui = UIColor(color)
        var r: CGFloat = 1, g: CGFloat = 1, b: CGFloat = 1, a: CGFloat = 1
        ui.getRed(&r, green: &g, blue: &b, alpha: &a)
        return RGBAColor(r: Double(r), g: Double(g), b: Double(b), a: Double(a))
    }
}
