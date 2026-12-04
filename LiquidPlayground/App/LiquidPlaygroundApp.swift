import SwiftUI

@main
struct LiquidPlaygroundApp: App {
    @State private var store = SandboxStore()
    @State private var renderer = MetalOpticalRenderer()
    @State private var audioEngine = LiquidAudioEngine()
    @State private var hapticsEngine = HapticsEngine()
    @State private var persistence = PersistenceManager()

    @State private var activeSheet: ActiveControlSheet? = nil
    @State private var hasRestoredSession: Bool = false

    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ZStack {
                SandboxStageView { elementID in
                    activeSheet = .inspectElement(elementID)
                }

                AdaptiveChromeView(activeSheet: $activeSheet)
            }
            .environment(store)
            .environment(renderer)
            .environment(audioEngine)
            .environment(hapticsEngine)
            .environment(persistence)
            .preferredColorScheme(.dark)
            .onAppear {
                if !hasRestoredSession {
                    hasRestoredSession = true
                    persistence.restoreSession(into: store)
                }
                renderer.store = store
                renderer.audioEngine = audioEngine
                renderer.hapticsEngine = hapticsEngine
                audioEngine.applyConfig(store.audioConfig)
                hapticsEngine.applyConfig(store.hapticsConfig)
            }
            .onChange(of: scenePhase) { _, phase in
                switch phase {
                case .active:
                    hapticsEngine.restartEngineIfNeeded()
                    audioEngine.applyConfig(store.audioConfig)
                case .background, .inactive:
                    audioEngine.endContinuousVoice()
                    hapticsEngine.endContinuousDrag()
                    persistence.saveSession(store: store)
                @unknown default:
                    break
                }
            }
        }
    }
}
