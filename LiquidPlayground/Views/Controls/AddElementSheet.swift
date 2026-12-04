import SwiftUI

struct AddElementSheet: View {
    @Environment(SandboxStore.self) private var store
    @Environment(LiquidAudioEngine.self) private var audioEngine
    @Environment(HapticsEngine.self) private var hapticsEngine
    @Environment(\.dismiss) private var dismiss

    @State private var badgeText: String = "Liquid"
    @State private var badgeSymbol: String = "sparkles"
    @State private var showBadgeSymbol: Bool = true
    @State private var showBadgeText: Bool = true

    private let badgeSymbolOptions = [
        "sparkles", "waveform", "drop.fill", "diamond.fill",
        "flame.fill", "atom", "moon.stars.fill", "eye.fill"
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    // Category 1: Geometric & Custom Shapes
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Geometric & Custom Shapes")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)

                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 94), spacing: 10)], spacing: 10) {
                            ForEach(ShapeKind.allCases) { shape in
                                Button {
                                    if shape == .customDrawn {
                                        dismiss()
                                        store.isDrawingFreehand = true
                                    } else {
                                        store.addElement(kind: .shape(shape))
                                        audioEngine.playSpawn()
                                        hapticsEngine.playTap()
                                        dismiss()
                                    }
                                } label: {
                                    VStack(spacing: 6) {
                                        Image(systemName: shape.symbolName)
                                            .font(.title2)
                                            .foregroundStyle(shape == .customDrawn ? .cyan : .primary)
                                        Text(shape == .customDrawn ? "Draw Freehand" : shape.displayName)
                                            .font(.caption.weight(.medium))
                                            .lineLimit(2)
                                            .multilineTextAlignment(.center)
                                    }
                                    .frame(maxWidth: .infinity, minHeight: 72)
                                    .padding(6)
                                    .background(
                                        shape == .customDrawn ? Color.cyan.opacity(0.18) : Color.secondary.opacity(0.12),
                                        in: RoundedRectangle(cornerRadius: 14)
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    // Category 2: Interactive Liquid Glass UI Fidget Widgets
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Interactive Liquid Glass UI Toys")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)

                        VStack(spacing: 8) {
                            ForEach(WidgetKind.allCases) { widget in
                                Button {
                                    store.addElement(kind: .widget(widget))
                                    audioEngine.playSpawn()
                                    hapticsEngine.playTap()
                                    dismiss()
                                } label: {
                                    HStack(spacing: 12) {
                                        Image(systemName: widget.symbolName)
                                            .font(.title3)
                                            .foregroundStyle(.cyan)
                                            .frame(width: 34)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(widget.displayName)
                                                .font(.subheadline.weight(.semibold))
                                            Text(widgetDescription(widget))
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                        Image(systemName: "plus.circle.fill")
                                            .foregroundStyle(.cyan)
                                    }
                                    .padding(12)
                                    .background(Color.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    // Category 3: Glass Typography & SF Symbol Badges
                    GroupBox("Glass Typography & SF Symbol Badge") {
                        VStack(alignment: .leading, spacing: 10) {
                            TextField("Badge Text", text: $badgeText)
                                .textFieldStyle(.roundedBorder)

                            HStack {
                                Toggle("Show Symbol", isOn: $showBadgeSymbol)
                                Toggle("Show Text", isOn: $showBadgeText)
                            }
                            .font(.caption)

                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(badgeSymbolOptions, id: \.self) { sym in
                                        Button {
                                            badgeSymbol = sym
                                        } label: {
                                            Image(systemName: sym)
                                                .font(.headline)
                                                .frame(width: 38, height: 38)
                                                .background(
                                                    badgeSymbol == sym ? Color.cyan.opacity(0.3) : Color.secondary.opacity(0.12),
                                                    in: Circle()
                                                )
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }

                            Button {
                                let cfg = BadgeConfig(
                                    text: badgeText,
                                    symbolName: badgeSymbol,
                                    showsSymbol: showBadgeSymbol,
                                    showsText: showBadgeText
                                )
                                store.addElement(kind: .badge(cfg))
                                audioEngine.playSpawn()
                                hapticsEngine.playTap()
                                dismiss()
                            } label: {
                                Label("Add Glass Badge", systemImage: "plus.rectangle.on.rectangle")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.glassProminent)
                            .tint(.cyan)
                            .disabled(!showBadgeSymbol && !showBadgeText)
                        }
                    }
                }
                .padding()
            }
            .navigationTitle("Add Glass Element")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func widgetDescription(_ widget: WidgetKind) -> String {
        switch widget {
        case .floatingNavBar: return "Drag smoothly across tabs with liquid highlight & detents"
        case .segmentedScrubber: return "Scrubbable glass thumb slider + segmented pills"
        case .expandableFABCluster: return "Morphing hub button expanding into 4 satellite lenses"
        case .magnifierLoupe: return "High-IOR optical inspection lens for patterns & stacks"
        case .buttonTrio: return "Native .glass & .glassProminent interactive buttons"
        }
    }
}
