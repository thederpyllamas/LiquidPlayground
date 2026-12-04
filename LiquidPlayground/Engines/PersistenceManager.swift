import Foundation
import UIKit
import Observation

@MainActor
@Observable
final class PersistenceManager {
    private let fileManager = FileManager.default

    private var baseDirectory: URL {
        let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        let dir = appSupport.appendingPathComponent("LiquidPlayground", isDirectory: true)
        if !fileManager.fileExists(atPath: dir.path) {
            try? fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    private var scenesURL: URL { baseDirectory.appendingPathComponent("saved_scenes.json") }
    private var patternPresetsURL: URL { baseDirectory.appendingPathComponent("pattern_presets.json") }
    private var activeSessionURL: URL { baseDirectory.appendingPathComponent("active_session.json") }
    private var photosDirectory: URL {
        let dir = baseDirectory.appendingPathComponent("Photos", isDirectory: true)
        if !fileManager.fileExists(atPath: dir.path) {
            try? fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    // MARK: - Scenes & Pattern Presets
    func saveScenes(_ scenes: [SandboxScene]) {
        saveJSON(scenes, to: scenesURL)
    }

    func loadScenes() -> [SandboxScene] {
        loadJSON([SandboxScene].self, from: scenesURL) ?? []
    }

    func savePatternPresets(_ presets: [NamedPatternPreset]) {
        saveJSON(presets, to: patternPresetsURL)
    }

    func loadPatternPresets() -> [NamedPatternPreset] {
        loadJSON([NamedPatternPreset].self, from: patternPresetsURL) ?? []
    }

    // MARK: - Active Session Persistence (Across App Restarts)
    struct PersistedSession: Codable {
        var scene: SandboxScene
        var audioConfig: AudioConfig
        var hapticsConfig: HapticsConfig
    }

    func saveSession(store: SandboxStore) {
        let session = PersistedSession(
            scene: store.exportScene(),
            audioConfig: store.audioConfig,
            hapticsConfig: store.hapticsConfig
        )
        saveJSON(session, to: activeSessionURL)
    }

    func restoreSession(into store: SandboxStore) {
        store.savedScenes = loadScenes()
        store.savedPatternPresets = loadPatternPresets()
        if let session = loadJSON(PersistedSession.self, from: activeSessionURL) {
            store.audioConfig = session.audioConfig
            store.hapticsConfig = session.hapticsConfig
            store.loadScene(session.scene, recordUndo: false)
            if let photoID = session.scene.photoState.photoID {
                store.originalPhotoImage = loadPhoto(id: photoID, suffix: "orig")
                store.croppedPortraitImage = loadPhoto(id: photoID, suffix: "port")
                store.croppedLandscapeImage = loadPhoto(id: photoID, suffix: "land")
                store.isPhotoTextureDirty = true
                store.isBackdropDirty = true
            }
        }
    }

    // MARK: - Non-Destructive Photo & Crop Image Persistence
    func savePhotoSet(
        id: UUID,
        original: UIImage?,
        croppedPortrait: UIImage?,
        croppedLandscape: UIImage?
    ) {
        if let original, let data = original.jpegData(compressionQuality: 0.92) {
            try? data.write(to: photoURL(id: id, suffix: "orig"), options: .atomic)
        }
        if let croppedPortrait, let data = croppedPortrait.jpegData(compressionQuality: 0.94) {
            try? data.write(to: photoURL(id: id, suffix: "port"), options: .atomic)
        }
        if let croppedLandscape, let data = croppedLandscape.jpegData(compressionQuality: 0.94) {
            try? data.write(to: photoURL(id: id, suffix: "land"), options: .atomic)
        }
    }

    func loadPhoto(id: UUID, suffix: String) -> UIImage? {
        let url = photoURL(id: id, suffix: suffix)
        guard let data = try? Data(contentsOf: url) else { return nil }
        return UIImage(data: data)
    }

    private func photoURL(id: UUID, suffix: String) -> URL {
        photosDirectory.appendingPathComponent("\(id.uuidString)_\(suffix).jpg")
    }

    private func saveJSON<T: Encodable>(_ value: T, to url: URL) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(value) else { return }
        try? data.write(to: url, options: .atomic)
    }

    private func loadJSON<T: Decodable>(_ type: T.Type, from url: URL) -> T? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
}
