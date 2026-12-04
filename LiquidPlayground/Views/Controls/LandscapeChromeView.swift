import SwiftUI

struct LandscapeChromeView: View {
    @Binding var activeSheet: ActiveControlSheet?
    @Environment(SandboxStore.self) private var store
    @State private var showTrailingInspector: Bool = true

    var body: some View {
        HStack(spacing: 0) {
            // Leading Floating Vertical Liquid Glass Rail
            GlassEffectContainer(spacing: 10) {
                VStack(spacing: 8) {
                    // 3-Way Vertical Mode Switcher
                    VStack(spacing: 4) {
                        ForEach(OpticalMode.allCases) { mode in
                            let selected = store.opticalMode == mode
                            Button {
                                store.opticalMode = mode
                            } label: {
                                Image(systemName: mode.symbolName)
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(selected ? .white : .white.opacity(0.65))
                                    .frame(width: 36, height: 32)
                                    .background(selected ? Color.white.opacity(0.24) : Color.clear, in: Circle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(4)
                    .glassEffect(.regular, in: Capsule())

                    VStack(spacing: 6) {
                        railButton("plus", label: "Add") { activeSheet = .addElement }
                        railButton("photo.artframe", label: "Backdrop") { activeSheet = .backgrounds }
                        railButton("waveform", label: "Synth") { activeSheet = .audioHaptics }
                        railButton("square.stack.3d.down.right", label: "Scenes") { activeSheet = .scenes }
                        if let selID = store.selectedElementID {
                            railButton("wand.and.stars", label: "Edit") { activeSheet = .inspectElement(selID) }
                        }
                    }
                    .padding(.vertical, 6)
                    .padding(.horizontal, 4)
                    .glassEffect(.regular, in: Capsule())

                    HStack(spacing: 4) {
                        Button { store.undo() } label: {
                            Image(systemName: "arrow.uturn.backward")
                                .font(.caption2.weight(.bold))
                                .frame(width: 28, height: 28)
                        }
                        .disabled(!store.canUndo)
                        .opacity(store.canUndo ? 1 : 0.4)

                        Button { store.redo() } label: {
                            Image(systemName: "arrow.uturn.forward")
                                .font(.caption2.weight(.bold))
                                .frame(width: 28, height: 28)
                        }
                        .disabled(!store.canRedo)
                        .opacity(store.canRedo ? 1 : 0.4)
                    }
                    .padding(4)
                    .glassEffect(.regular, in: Capsule())

                    Button {
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.8)) {
                            store.isZenMode = true
                        }
                    } label: {
                        Image(systemName: "eye.slash")
                            .font(.caption.weight(.semibold))
                            .frame(width: 34, height: 34)
                    }
                    .glassEffect(.regular.interactive(), in: Circle())
                }
            }
            .padding(.leading, 8)
            .padding(.vertical, 8)

            Spacer()

            // Trailing Compact Collapsible Optical Inspector Panel
            VStack(alignment: .trailing, spacing: 8) {
                Button {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) {
                        showTrailingInspector.toggle()
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: showTrailingInspector ? "sidebar.right" : "slider.horizontal.3")
                        Text(store.opticalMode.displayName)
                            .font(.caption.weight(.semibold))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                }
                .glassEffect(.regular.interactive(), in: Capsule())

                if showTrailingInspector {
                    ScrollView {
                        OpticalInspectorView()
                            .padding(12)
                    }
                    .frame(width: 268)
                    .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 22))
                    .transition(.move(edge: .trailing).combined(with: .opacity))
                } else {
                    Spacer()
                }
            }
            .padding(.trailing, 8)
            .padding(.vertical, 8)
        }
    }

    private func railButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 36, height: 32)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
