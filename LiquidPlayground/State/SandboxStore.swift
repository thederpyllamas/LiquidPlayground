import SwiftUI
import Observation

@MainActor
@Observable
final class SandboxStore {
    // MARK: - Optical Engine State
    var opticalMode: OpticalMode = .native
    var nativeConfig: NativeGlassConfig = NativeGlassConfig()
    var mercuryConfig: MercuryGlassConfig = MercuryGlassConfig()
    var stainedConfig: StainedGlassConfig = StainedGlassConfig()

    // MARK: - Scene Elements & Shapes
    var elements: [GlassElement] = []
    var customShapes: [CustomDrawnShape] = []
    var selectedElementID: UUID? = nil
    var multiSelectedIDs: Set<UUID> = []
    var isMultiSelectMode: Bool = false

    // MARK: - Backdrop State
    var backdropSource: BackdropSource = .pattern
    var patternConfig: PatternConfig = PatternConfig()
    var photoState: PhotoBackdropState = PhotoBackdropState()
    var croppedPortraitImage: UIImage? = nil
    var croppedLandscapeImage: UIImage? = nil
    var originalPhotoImage: UIImage? = nil
    var savedPatternPresets: [NamedPatternPreset] = []

    // MARK: - Playground Motion & UI Modes
    var playgroundMotionEnabled: Bool = false
    var playgroundMotionStyle: PlaygroundMotionStyle = .gentleDrift
    var isZenMode: Bool = false
    var isDrawingFreehand: Bool = false
    var currentSceneName: String = "Nav Bar Fidget"
    var savedScenes: [SandboxScene] = []

    // MARK: - Audio & Haptics Configuration
    var audioConfig: AudioConfig = AudioConfig()
    var hapticsConfig: HapticsConfig = HapticsConfig()

    // MARK: - Transient Interaction / Backdrop Signals
    var canvasSize: CGSize = CGSize(width: 390, height: 844)
    var isBackdropDirty: Bool = true
    var isPhotoTextureDirty: Bool = true
    var lastRipplePoint: CGPoint = CGPoint(x: 0.5, y: 0.5)
    var lastRippleTimestamp: TimeInterval = -10.0

    // MARK: - Undo / Redo Stacks
    private var undoStack: [SandboxUndoSnapshot] = []
    private var redoStack: [SandboxUndoSnapshot] = []
    private let maxUndoDepth = 40

    var canUndo: Bool { !undoStack.isEmpty }
    var canRedo: Bool { !redoStack.isEmpty }

    var isLandscape: Bool {
        canvasSize.width > canvasSize.height
    }

    var sortedElements: [GlassElement] {
        elements.sorted { $0.zIndex < $1.zIndex }
    }

    var selectedElement: GlassElement? {
        guard let id = selectedElementID else { return nil }
        return elements.first(where: { $0.id == id })
    }

    var activeCropTransform: CropTransform {
        get { isLandscape ? photoState.landscapeCrop : photoState.portraitCrop }
        set {
            if isLandscape {
                photoState.landscapeCrop = newValue
            } else {
                photoState.portraitCrop = newValue
            }
            isPhotoTextureDirty = true
            isBackdropDirty = true
        }
    }

    var activeCroppedImage: UIImage? {
        if isLandscape {
            return croppedLandscapeImage ?? croppedPortraitImage ?? originalPhotoImage
        } else {
            return croppedPortraitImage ?? croppedLandscapeImage ?? originalPhotoImage
        }
    }

    var showPerformanceWarning: Bool {
        elements.count > 20
    }

    // MARK: - Init
    init() {
        loadScene(PresetScenes.navBarFidget, recordUndo: false)
    }

    // MARK: - Scene Loading & Exporting
    func exportScene(name: String? = nil) -> SandboxScene {
        SandboxScene(
            name: name ?? currentSceneName,
            updatedAt: Date(),
            opticalMode: opticalMode,
            nativeConfig: nativeConfig,
            mercuryConfig: mercuryConfig,
            stainedConfig: stainedConfig,
            elements: elements,
            customShapes: customShapes,
            backdropSource: backdropSource,
            patternConfig: patternConfig,
            photoState: photoState,
            playgroundMotionEnabled: playgroundMotionEnabled,
            playgroundMotionStyle: playgroundMotionStyle
        )
    }

    func loadScene(_ scene: SandboxScene, recordUndo: Bool = true) {
        if recordUndo { commitUndoSnapshot() }
        currentSceneName = scene.name
        opticalMode = scene.opticalMode
        nativeConfig = scene.nativeConfig
        mercuryConfig = scene.mercuryConfig
        stainedConfig = scene.stainedConfig
        elements = scene.elements
        customShapes = scene.customShapes
        backdropSource = scene.backdropSource
        patternConfig = scene.patternConfig
        photoState = scene.photoState
        playgroundMotionEnabled = scene.playgroundMotionEnabled
        playgroundMotionStyle = scene.playgroundMotionStyle
        selectedElementID = scene.elements.last?.id
        multiSelectedIDs.removeAll()
        isBackdropDirty = true
        isPhotoTextureDirty = true
    }

    // MARK: - Undo / Redo
    func makeSnapshot() -> SandboxUndoSnapshot {
        SandboxUndoSnapshot(
            elements: elements,
            customShapes: customShapes,
            opticalMode: opticalMode,
            nativeConfig: nativeConfig,
            mercuryConfig: mercuryConfig,
            stainedConfig: stainedConfig
        )
    }

    func commitUndoSnapshot() {
        let snap = makeSnapshot()
        if undoStack.last == snap { return }
        undoStack.append(snap)
        if undoStack.count > maxUndoDepth {
            undoStack.removeFirst()
        }
        redoStack.removeAll()
    }

    func undo() {
        guard let prev = undoStack.popLast() else { return }
        redoStack.append(makeSnapshot())
        applySnapshot(prev)
    }

    func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(makeSnapshot())
        applySnapshot(next)
    }

    private func applySnapshot(_ snap: SandboxUndoSnapshot) {
        elements = snap.elements
        customShapes = snap.customShapes
        opticalMode = snap.opticalMode
        nativeConfig = snap.nativeConfig
        mercuryConfig = snap.mercuryConfig
        stainedConfig = snap.stainedConfig
        if let sel = selectedElementID, !elements.contains(where: { $0.id == sel }) {
            selectedElementID = elements.last?.id
        }
    }

    // MARK: - Element CRUD & Scene Actions
    func addElement(kind: ElementKind, tint: RGBAColor? = nil, customShapeID: UUID? = nil) {
        commitUndoSnapshot()
        let nextZ = (elements.map(\.zIndex).max() ?? -1) + 1
        let paletteTint = tint ?? randomAccentTint(index: elements.count)
        let jitterX = 0.5 + Double.random(in: -0.10...0.10)
        let jitterY = 0.5 + Double.random(in: -0.10...0.10)
        var element = GlassElement.makeDefault(
            kind: kind,
            at: CGPoint(x: jitterX, y: jitterY),
            zIndex: nextZ,
            tint: paletteTint,
            customShapeID: customShapeID
        )
        element.velocityX = Double.random(in: -0.05...0.05)
        element.velocityY = Double.random(in: -0.05...0.05)
        elements.append(element)
        selectedElementID = element.id
    }

    func addFreehandShape(points: [CGPoint], aspectRatio: Double) {
        commitUndoSnapshot()
        let shape = CustomDrawnShape(
            name: "Drawn #\(customShapes.count + 1)",
            normalizedPoints: points,
            aspectRatio: aspectRatio
        )
        customShapes.append(shape)
        let nextZ = (elements.map(\.zIndex).max() ?? -1) + 1
        var element = GlassElement.makeDefault(
            kind: .shape(.customDrawn),
            at: CGPoint(x: 0.5, y: 0.5),
            zIndex: nextZ,
            tint: randomAccentTint(index: elements.count),
            customShapeID: shape.id
        )
        if aspectRatio > 1.0 {
            element.baseSize = CGSize(width: 164, height: max(84, 164 / aspectRatio))
        } else {
            element.baseSize = CGSize(width: max(84, 164 * aspectRatio), height: 164)
        }
        elements.append(element)
        selectedElementID = element.id
        isDrawingFreehand = false
    }

    func duplicateElement(_ id: UUID) {
        guard let original = elements.first(where: { $0.id == id }) else { return }
        commitUndoSnapshot()
        var copy = original
        copy.id = UUID()
        copy.zIndex = (elements.map(\.zIndex).max() ?? 0) + 1
        copy.normalizedCenter = CGPoint(
            x: min(0.88, original.normalizedCenter.x + 0.06),
            y: min(0.86, original.normalizedCenter.y + 0.06)
        )
        elements.append(copy)
        selectedElementID = copy.id
    }

    func deleteElement(_ id: UUID) {
        guard elements.contains(where: { $0.id == id }) else { return }
        commitUndoSnapshot()
        elements.removeAll { $0.id == id }
        multiSelectedIDs.remove(id)
        if selectedElementID == id {
            selectedElementID = elements.last?.id
        }
    }

    func updateElement(_ id: UUID, mutate: (inout GlassElement) -> Void) {
        guard let idx = elements.firstIndex(where: { $0.id == id }) else { return }
        mutate(&elements[idx])
    }

    func toggleLock(_ id: UUID) {
        commitUndoSnapshot()
        updateElement(id) { $0.isLocked.toggle() }
    }

    // MARK: - Z-Order Operations
    func bringToFront(_ id: UUID) {
        guard elements.contains(where: { $0.id == id }) else { return }
        commitUndoSnapshot()
        let maxZ = elements.map(\.zIndex).max() ?? 0
        updateElement(id) { $0.zIndex = maxZ + 1 }
        normalizeZIndices()
    }

    func sendToBack(_ id: UUID) {
        guard elements.contains(where: { $0.id == id }) else { return }
        commitUndoSnapshot()
        let minZ = elements.map(\.zIndex).min() ?? 0
        updateElement(id) { $0.zIndex = minZ - 1 }
        normalizeZIndices()
    }

    func bringForward(_ id: UUID) {
        let sorted = sortedElements
        guard let pos = sorted.firstIndex(where: { $0.id == id }), pos < sorted.count - 1 else { return }
        commitUndoSnapshot()
        let nextID = sorted[pos + 1].id
        let zA = sorted[pos].zIndex
        let zB = sorted[pos + 1].zIndex
        updateElement(id) { $0.zIndex = zB }
        updateElement(nextID) { $0.zIndex = zA }
        normalizeZIndices()
    }

    func sendBackward(_ id: UUID) {
        let sorted = sortedElements
        guard let pos = sorted.firstIndex(where: { $0.id == id }), pos > 0 else { return }
        commitUndoSnapshot()
        let prevID = sorted[pos - 1].id
        let zA = sorted[pos].zIndex
        let zB = sorted[pos - 1].zIndex
        updateElement(id) { $0.zIndex = zB }
        updateElement(prevID) { $0.zIndex = zA }
        normalizeZIndices()
    }

    private func normalizeZIndices() {
        let orderedIDs = sortedElements.map(\.id)
        for (idx, eid) in orderedIDs.enumerated() {
            if let arrayIdx = elements.firstIndex(where: { $0.id == eid }) {
                elements[arrayIdx].zIndex = idx
            }
        }
    }

    // MARK: - Native Union Welding
    func weldSelectedElements() {
        guard multiSelectedIDs.count >= 2 else { return }
        commitUndoSnapshot()
        let groupID = "union-\(UUID().uuidString.prefix(8))"
        for idx in elements.indices where multiSelectedIDs.contains(elements[idx].id) {
            elements[idx].unionGroupID = groupID
        }
    }

    func unweldElement(_ id: UUID) {
        commitUndoSnapshot()
        updateElement(id) { $0.unionGroupID = nil }
    }

    func unweldMultiSelected() {
        guard !multiSelectedIDs.isEmpty else { return }
        commitUndoSnapshot()
        for idx in elements.indices where multiSelectedIDs.contains(elements[idx].id) {
            elements[idx].unionGroupID = nil
        }
    }

    // MARK: - Canvas-Wide Operations
    func scatterElements() {
        commitUndoSnapshot()
        for idx in elements.indices where !elements[idx].isLocked {
            elements[idx].normalizedCenter = CGPoint(
                x: Double.random(in: 0.18...0.82),
                y: Double.random(in: 0.20...0.80)
            )
            elements[idx].rotationDegrees = Double.random(in: -30...30)
            elements[idx].velocityX = Double.random(in: -0.07...0.07)
            elements[idx].velocityY = Double.random(in: -0.07...0.07)
        }
    }

    func clearAllElements() {
        guard !elements.isEmpty else { return }
        commitUndoSnapshot()
        elements.removeAll()
        selectedElementID = nil
        multiSelectedIDs.removeAll()
    }

    // MARK: - Playground Motion Physics Tick
    func stepPhysics(dt: Double, activelyDraggedID: UUID?) {
        let clampedDT = min(max(dt, 0.0), 1.0 / 20.0)
        guard clampedDT > 0 else { return }

        // Animate expandable FAB morph progress smoothly regardless of Playground Motion
        for idx in elements.indices {
            if case .widget(.expandableFABCluster) = elements[idx].kind {
                let target = elements[idx].widgetState.isExpanded ? 1.0 : 0.0
                let current = elements[idx].widgetState.expandProgress
                if abs(target - current) > 0.002 {
                    elements[idx].widgetState.expandProgress += (target - current) * min(1.0, clampedDT * 11.0)
                } else if current != target {
                    elements[idx].widgetState.expandProgress = target
                }
            }
        }

        guard playgroundMotionEnabled else { return }

        for idx in elements.indices {
            if elements[idx].isLocked || elements[idx].id == activelyDraggedID { continue }

            var pos = elements[idx].normalizedCenter
            var vx = elements[idx].velocityX
            var vy = elements[idx].velocityY

            if abs(vx) < 0.004 && abs(vy) < 0.004 {
                vx = Double.random(in: -0.045...0.045)
                vy = Double.random(in: -0.045...0.045)
            }

            switch playgroundMotionStyle {
            case .gentleDrift:
                pos.x += vx * clampedDT
                pos.y += vy * clampedDT
            case .orbitalSwirl:
                let dx = pos.x - 0.5
                let dy = pos.y - 0.5
                let dist = max(0.08, hypot(dx, dy))
                // Tangential swirl + gentle spring toward 0.24 radius
                let tx = -dy / dist
                let ty = dx / dist
                let radialPull = (0.22 - dist) * 0.35
                vx = tx * 0.09 + (dx / dist) * radialPull
                vy = ty * 0.09 + (dy / dist) * radialPull
                pos.x += vx * clampedDT
                pos.y += vy * clampedDT
            case .wallBounce:
                pos.x += vx * 1.45 * clampedDT
                pos.y += vy * 1.45 * clampedDT
            }

            let minBound = 0.11
            let maxBound = 0.89
            if pos.x < minBound {
                pos.x = minBound
                vx = abs(vx)
            } else if pos.x > maxBound {
                pos.x = maxBound
                vx = -abs(vx)
            }
            if pos.y < minBound {
                pos.y = minBound
                vy = abs(vy)
            } else if pos.y > maxBound {
                pos.y = maxBound
                vy = -abs(vy)
            }

            elements[idx].normalizedCenter = pos
            elements[idx].velocityX = vx
            elements[idx].velocityY = vy
        }
    }

    private func randomAccentTint(index: Int) -> RGBAColor {
        let choices: [RGBAColor] = [.cyan, .magenta, .electricBlue, .amber, .emerald, .violet, .ruby]
        return choices[index % choices.count]
    }
}
