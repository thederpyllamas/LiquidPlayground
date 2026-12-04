import Foundation

enum PlaygroundMotionStyle: String, Codable, CaseIterable, Identifiable, Sendable {
    case gentleDrift
    case orbitalSwirl
    case wallBounce

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .gentleDrift: return "Gentle Drift"
        case .orbitalSwirl: return "Orbital Swirl"
        case .wallBounce: return "Wall Bounce"
        }
    }
}

/// Complete serializable snapshot of a LiquidPlayground scene.
struct SandboxScene: Codable, Identifiable, Equatable, Sendable {
    var id: UUID = UUID()
    var name: String = "Untitled Scene"
    var updatedAt: Date = Date()

    var opticalMode: OpticalMode = .native
    var nativeConfig: NativeGlassConfig = NativeGlassConfig()
    var mercuryConfig: MercuryGlassConfig = MercuryGlassConfig()
    var stainedConfig: StainedGlassConfig = StainedGlassConfig()

    var elements: [GlassElement] = []
    var customShapes: [CustomDrawnShape] = []

    var backdropSource: BackdropSource = .pattern
    var patternConfig: PatternConfig = PatternConfig()
    var photoState: PhotoBackdropState = PhotoBackdropState()

    var playgroundMotionEnabled: Bool = false
    var playgroundMotionStyle: PlaygroundMotionStyle = .gentleDrift
}

/// Lightweight undo/redo snapshot capturing canvas state cleanly.
struct SandboxUndoSnapshot: Equatable, Sendable {
    var elements: [GlassElement]
    var customShapes: [CustomDrawnShape]
    var opticalMode: OpticalMode
    var nativeConfig: NativeGlassConfig
    var mercuryConfig: MercuryGlassConfig
    var stainedConfig: StainedGlassConfig
}
