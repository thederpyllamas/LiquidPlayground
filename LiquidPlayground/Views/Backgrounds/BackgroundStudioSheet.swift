import SwiftUI

struct BackgroundStudioSheet: View {
    @Environment(SandboxStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    Picker("Backdrop Source", selection: Binding(
                        get: { store.backdropSource },
                        set: {
                            store.backdropSource = $0
                            store.isBackdropDirty = true
                        }
                    )) {
                        ForEach(BackdropSource.allCases) { src in
                            Text(src.displayName).tag(src)
                        }
                    }
                    .pickerStyle(.segmented)

                    if store.backdropSource == .pattern {
                        PatternStudioView()
                    } else {
                        ImageBackgroundPickerView()
                    }
                }
                .padding()
            }
            .navigationTitle("Background Studio")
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
