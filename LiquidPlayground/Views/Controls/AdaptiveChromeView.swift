import SwiftUI

struct AdaptiveChromeView: View {
    @Binding var activeSheet: ActiveControlSheet?
    @Environment(SandboxStore.self) private var store

    var body: some View {
        Group {
            if !store.isZenMode && !store.isDrawingFreehand {
                if store.isLandscape {
                    LandscapeChromeView(activeSheet: $activeSheet)
                } else {
                    PortraitChromeView(activeSheet: $activeSheet)
                }
            }
        }
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .addElement:
                AddElementSheet()
            case .backgrounds:
                BackgroundStudioSheet()
            case .audioHaptics:
                AudioHapticsStudioSheet()
            case .opticalLab:
                OpticalInspectorSheet()
            case .scenes:
                SceneManagerSheet()
            case .inspectElement(let id):
                ElementInspectorPopover(elementID: id)
            }
        }
    }
}
