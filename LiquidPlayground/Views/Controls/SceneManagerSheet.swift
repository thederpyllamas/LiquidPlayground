import SwiftUI

struct SceneManagerSheet: View {
    @Environment(SandboxStore.self) private var store
    @Environment(PersistenceManager.self) private var persistence
    @Environment(\.dismiss) private var dismiss

    @State private var sceneName: String = ""
    @State private var showSavePrompt: Bool = false

    var body: some View {
        NavigationStack {
            List {
                Section("Curated Starter Presets") {
                    ForEach(PresetScenes.all) { preset in
                        Button {
                            store.loadScene(preset)
                            dismiss()
                        } label: {
                            HStack {
                                Image(systemName: preset.opticalMode.symbolName)
                                    .foregroundStyle(.cyan)
                                    .frame(width: 26)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(preset.name)
                                        .font(.subheadline.weight(.semibold))
                                    Text("\(preset.opticalMode.fullTitle) · \(preset.elements.count) items")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                if store.currentSceneName == preset.name {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(.cyan)
                                }
                            }
                        }
                    }
                }

                Section {
                    Button {
                        sceneName = store.currentSceneName
                        showSavePrompt = true
                    } label: {
                        Label("Save Current Scene", systemImage: "square.and.arrow.down")
                    }

                    if store.savedScenes.isEmpty {
                        Text("No saved custom scenes yet.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(store.savedScenes) { saved in
                            HStack {
                                Button {
                                    store.loadScene(saved)
                                    dismiss()
                                } label: {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(saved.name)
                                            .font(.subheadline.weight(.semibold))
                                        Text("\(saved.opticalMode.fullTitle) · \(saved.elements.count) items")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                Spacer()
                            }
                        }
                        .onDelete { offsets in
                            store.savedScenes.remove(atOffsets: offsets)
                            persistence.saveScenes(store.savedScenes)
                        }
                    }
                } header: {
                    Text("Saved Scenes")
                }

                Section("Canvas Actions") {
                    Button {
                        store.scatterElements()
                        dismiss()
                    } label: {
                        Label("Scatter Elements", systemImage: "shuffle")
                    }
                    Button(role: .destructive) {
                        store.clearAllElements()
                        dismiss()
                    } label: {
                        Label("Clear All Elements", systemImage: "trash")
                    }
                }
            }
            .navigationTitle("Scenes & Presets")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .alert("Save Scene", isPresented: $showSavePrompt) {
                TextField("Scene Name", text: $sceneName)
                Button("Save") {
                    let clean = sceneName.trimmingCharacters(in: .whitespacesAndNewlines)
                    let finalName = clean.isEmpty ? "Scene \(store.savedScenes.count + 1)" : clean
                    store.currentSceneName = finalName
                    let exported = store.exportScene(name: finalName)
                    if let idx = store.savedScenes.firstIndex(where: { $0.name == finalName }) {
                        store.savedScenes[idx] = exported
                    } else {
                        store.savedScenes.insert(exported, at: 0)
                    }
                    persistence.saveScenes(store.savedScenes)
                }
                Button("Cancel", role: .cancel) {}
            }
        }
        .presentationDetents([.medium, .large])
    }
}
