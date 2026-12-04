import SwiftUI

enum ActiveControlSheet: Identifiable {
    case addElement
    case backgrounds
    case audioHaptics
    case opticalLab
    case scenes
    case inspectElement(UUID)

    var id: String {
        switch self {
        case .addElement: return "addElement"
        case .backgrounds: return "backgrounds"
        case .audioHaptics: return "audioHaptics"
        case .opticalLab: return "opticalLab"
        case .scenes: return "scenes"
        case .inspectElement(let uuid): return "inspect-\(uuid.uuidString)"
        }
    }
}

struct PortraitChromeView: View {
    @Binding var activeSheet: ActiveControlSheet?
    @Environment(SandboxStore.self) private var store

    var body: some View {
        VStack {
            // Top Floating Liquid Glass Bar
            GlassEffectContainer(spacing: 10) {
                HStack(spacing: 8) {
                    // 3-Way Live Optical Mode Switcher
                    HStack(spacing: 2) {
                        ForEach(OpticalMode.allCases) { mode in
                            let selected = store.opticalMode == mode
                            Button {
                                store.opticalMode = mode
                            } label: {
                                Text(mode.displayName)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(selected ? .white : .white.opacity(0.72))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 7)
                                    .background(selected ? Color.white.opacity(0.24) : Color.clear, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(3)
                    .glassEffect(.regular, in: Capsule())

                    Spacer(minLength: 4)

                    HStack(spacing: 6) {
                        Button { store.undo() } label: {
                            Image(systemName: "arrow.uturn.backward")
                                .font(.caption.weight(.semibold))
                                .frame(width: 34, height: 34)
                        }
                        .glassEffect(.regular.interactive(), in: Circle())
                        .disabled(!store.canUndo)
                        .opacity(store.canUndo ? 1 : 0.45)

                        Button { store.redo() } label: {
                            Image(systemName: "arrow.uturn.forward")
                                .font(.caption.weight(.semibold))
                                .frame(width: 34, height: 34)
                        }
                        .glassEffect(.regular.interactive(), in: Circle())
                        .disabled(!store.canRedo)
                        .opacity(store.canRedo ? 1 : 0.45)

                        Button { activeSheet = .scenes } label: {
                            Image(systemName: "square.stack.3d.down.right")
                                .font(.caption.weight(.semibold))
                                .frame(width: 34, height: 34)
                        }
                        .glassEffect(.regular.interactive(), in: Circle())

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
            }
            .padding(.horizontal, 12)
            .padding(.top, 4)

            if store.showPerformanceWarning {
                Label("\(store.elements.count) elements active — keeping 60 fps budget", systemImage: "gauge.with.dots.needle.67percent")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.orange)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .glassEffect(.clear, in: Capsule())
                    .padding(.top, 4)
            }

            Spacer()

            // Bottom Floating Liquid Glass Dock
            GlassEffectContainer(spacing: 12) {
                HStack(spacing: 10) {
                    dockButton("Add", symbol: "plus") { activeSheet = .addElement }
                    dockButton("Backdrop", symbol: "photo.artframe") { activeSheet = .backgrounds }
                    dockButton("Optical", symbol: "slider.horizontal.3") { activeSheet = .opticalLab }
                    dockButton("Audio/Haptics", symbol: "waveform") { activeSheet = .audioHaptics }

                    if let selID = store.selectedElementID {
                        dockButton("Edit", symbol: "wand.and.stars") { activeSheet = .inspectElement(selID) }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .glassEffect(.regular, in: Capsule())
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 6)
        }
    }

    private func dockButton(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: symbol)
                    .font(.system(size: 16, weight: .semibold))
                Text(title)
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .lineLimit(1)
            }
            .foregroundStyle(.white)
            .frame(minWidth: 52, minHeight: 40)
        }
        .buttonStyle(.plain)
    }
}
