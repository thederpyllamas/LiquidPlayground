import SwiftUI

struct ZenModeOverlay: View {
    @Environment(SandboxStore.self) private var store
    @State private var showHint = true

    var body: some View {
        VStack {
            HStack {
                Spacer()
                Button {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) {
                        store.isZenMode = false
                    }
                } label: {
                    Image(systemName: "arrow.down.right.and.arrow.up.left")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.75))
                        .frame(width: 38, height: 38)
                }
                .glassEffect(.clear.interactive(), in: Circle())
                .padding(.trailing, 14)
                .padding(.top, 10)
            }

            Spacer()

            if showHint {
                Text("Zen Mode · Triple-tap background to restore UI")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.white.opacity(0.85))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .glassEffect(.clear, in: Capsule())
                    .padding(.bottom, 22)
                    .transition(.opacity)
            }
        }
        .onAppear {
            showHint = true
            Task {
                try? await Task.sleep(for: .seconds(2.4))
                withAnimation(.easeOut(duration: 0.45)) {
                    showHint = false
                }
            }
        }
    }
}
