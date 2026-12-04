import SwiftUI

struct AudioHapticsStudioSheet: View {
    @Environment(SandboxStore.self) private var store
    @Environment(LiquidAudioEngine.self) private var audioEngine
    @Environment(HapticsEngine.self) private var hapticsEngine
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        @Bindable var bindableStore = store

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    // MARK: - Sound Synthesizer Studio
                    GroupBox {
                        VStack(alignment: .leading, spacing: 12) {
                            Toggle("Sound Effects Enabled", isOn: Binding(
                                get: { store.audioConfig.isEnabled },
                                set: { val in
                                    store.audioConfig.isEnabled = val
                                    store.audioConfig.preset = val ? .custom : .muted
                                    audioEngine.applyConfig(store.audioConfig)
                                }
                            ))
                            .font(.subheadline.weight(.semibold))

                            // Sound Presets
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(AudioPreset.allCases.filter { $0 != .custom }) { preset in
                                        let active = store.audioConfig.preset == preset
                                        Button(preset.displayName) {
                                            store.audioConfig = AudioConfig.applyingPreset(preset, current: store.audioConfig)
                                            audioEngine.applyConfig(store.audioConfig)
                                            if store.audioConfig.isEnabled {
                                                audioEngine.playTap(for: .shape(.circle), normalizedY: 0.5)
                                            }
                                        }
                                        .font(.caption.weight(.semibold))
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 6)
                                        .background(active ? Color.cyan.opacity(0.32) : Color.secondary.opacity(0.14), in: Capsule())
                                        .buttonStyle(.plain)
                                    }
                                }
                            }

                            audioSlider("Master Volume", value: $bindableStore.audioConfig.masterVolume, range: 0...1, format: "%.0f%%", scale: 100)

                            Toggle("Mix with Background Music", isOn: $bindableStore.audioConfig.mixWithBackgroundMusic)
                                .font(.caption.weight(.medium))

                            Divider()

                            Picker("Waveform", selection: $bindableStore.audioConfig.waveform) {
                                ForEach(SynthWaveform.allCases) { wf in
                                    Text(wf.displayName).tag(wf)
                                }
                            }
                            .pickerStyle(.menu)

                            if store.audioConfig.waveform == .crystalFMBell {
                                audioSlider("FM Harmonic Ratio", value: $bindableStore.audioConfig.fmHarmonicRatio, range: 1.0...5.0, format: "%.2f")
                            } else if store.audioConfig.waveform == .pulse {
                                audioSlider("Pulse Width", value: $bindableStore.audioConfig.pulseWidth, range: 0.1...0.9, format: "%.0f%%", scale: 100)
                            }

                            Picker("Drag Mapping Axis", selection: $bindableStore.audioConfig.mappingAxis) {
                                ForEach(PitchMappingAxis.allCases) { axis in
                                    Text(axis.displayName).tag(axis)
                                }
                            }
                            .pickerStyle(.menu)

                            Picker("Pitch Quantization Scale", selection: $bindableStore.audioConfig.scale) {
                                ForEach(MusicalScale.allCases) { scale in
                                    Text(scale.displayName).tag(scale)
                                }
                            }
                            .pickerStyle(.menu)

                            HStack {
                                Stepper("Base: \(midiName(store.audioConfig.baseMidiNote))", value: $bindableStore.audioConfig.baseMidiNote, in: 48...84)
                                Stepper("Oct: \(store.audioConfig.octaveSpan)", value: $bindableStore.audioConfig.octaveSpan, in: 1...3)
                            }
                            .font(.caption)

                            audioSlider("Portamento Glide", value: $bindableStore.audioConfig.portamentoMs, range: 0...250, format: "%.0f ms")
                            audioSlider("Attack", value: $bindableStore.audioConfig.attackMs, range: 2...120, format: "%.0f ms")
                            audioSlider("Release", value: $bindableStore.audioConfig.releaseMs, range: 20...600, format: "%.0f ms")
                            audioSlider("Filter Cutoff", value: $bindableStore.audioConfig.filterCutoff, range: 220...10000, format: "%.0f Hz")
                            audioSlider("Filter Resonance", value: $bindableStore.audioConfig.filterResonance, range: 0.05...0.90, format: "%.2f")
                            audioSlider("Reverb Wet Mix", value: $bindableStore.audioConfig.reverbMix, range: 0...1, format: "%.0f%%", scale: 100)
                            audioSlider("Delay Wet Mix", value: $bindableStore.audioConfig.delayMix, range: 0...1, format: "%.0f%%", scale: 100)

                            Button {
                                audioEngine.playTap(for: .shape(.circle), normalizedY: 0.4)
                            } label: {
                                Label("Test Synth Voice", systemImage: "waveform.path.ecg")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.glass)
                        }
                    } label: {
                        Label("Procedural Waveform Synth", systemImage: "waveform")
                    }

                    // MARK: - CoreHaptics Engine Studio
                    GroupBox {
                        VStack(alignment: .leading, spacing: 12) {
                            Toggle("CoreHaptics Enabled", isOn: Binding(
                                get: { store.hapticsConfig.isEnabled },
                                set: { val in
                                    store.hapticsConfig.isEnabled = val
                                    store.hapticsConfig.preset = val ? .custom : .off
                                    hapticsEngine.applyConfig(store.hapticsConfig)
                                }
                            ))
                            .font(.subheadline.weight(.semibold))

                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(HapticsPreset.allCases.filter { $0 != .custom }) { preset in
                                        let active = store.hapticsConfig.preset == preset
                                        Button(preset.displayName) {
                                            store.hapticsConfig = HapticsConfig.applyingPreset(preset, current: store.hapticsConfig)
                                            hapticsEngine.applyConfig(store.hapticsConfig)
                                            if store.hapticsConfig.isEnabled { hapticsEngine.playTap() }
                                        }
                                        .font(.caption.weight(.semibold))
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 6)
                                        .background(active ? Color.mint.opacity(0.32) : Color.secondary.opacity(0.14), in: Capsule())
                                        .buttonStyle(.plain)
                                    }
                                }
                            }

                            hapticsSlider("Global Intensity", value: $bindableStore.hapticsConfig.globalIntensity)
                            hapticsSlider("Global Sharpness", value: $bindableStore.hapticsConfig.globalSharpness)

                            Divider()

                            Toggle("Tap Highlight Transient", isOn: $bindableStore.hapticsConfig.tapEnabled)
                            Toggle("Continuous Wet-Glass Drag Texture", isOn: $bindableStore.hapticsConfig.continuousDragEnabled)
                            Toggle("Nav Bar & Slider Detents", isOn: $bindableStore.hapticsConfig.detentsEnabled)
                            Toggle("Mode-Aware Merge / Edge-Clink", isOn: $bindableStore.hapticsConfig.overlapEnabled)
                            Toggle("15° Rotation Snap Ticks", isOn: $bindableStore.hapticsConfig.rotationSnapEnabled)
                        }
                        .font(.caption.weight(.medium))
                    } label: {
                        Label("CoreHaptics Engine", systemImage: "iphone.radiowaves.left.and.right")
                    }
                }
                .padding()
            }
            .navigationTitle("Audio & Haptics")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .onChange(of: store.audioConfig) { _, cfg in
                audioEngine.applyConfig(cfg)
            }
            .onChange(of: store.hapticsConfig) { _, cfg in
                hapticsEngine.applyConfig(cfg)
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func audioSlider(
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
            Slider(value: Binding(
                get: { value.wrappedValue },
                set: {
                    value.wrappedValue = $0
                    store.audioConfig.preset = .custom
                }
            ), in: range)
        }
    }

    private func hapticsSlider(_ title: String, value: Binding<Double>) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(title).font(.caption.weight(.medium))
                Spacer()
                Text(String(format: "%.0f%%", value.wrappedValue * 100))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Slider(value: Binding(
                get: { value.wrappedValue },
                set: {
                    value.wrappedValue = $0
                    store.hapticsConfig.preset = .custom
                }
            ), in: 0...1)
        }
    }

    private func midiName(_ midi: Int) -> String {
        let names = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
        let octave = (midi / 12) - 1
        return "\(names[midi % 12])\(octave)"
    }
}
