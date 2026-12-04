import SwiftUI

/// Freehand closed-loop shape drawing overlay with Catmull-Rom spline smoothing.
/// Automatically converts the stroke into a normalized CustomDrawnShape and bakes it via GPU JFA.
struct FreehandShapeDrawerView: View {
    @Environment(SandboxStore.self) private var store
    @Environment(LiquidAudioEngine.self) private var audioEngine
    @Environment(HapticsEngine.self) private var hapticsEngine

    @State private var rawPoints: [CGPoint] = []
    @State private var smoothedPreview: [CGPoint] = []

    var body: some View {
        ZStack {
            Color.black.opacity(0.45)
                .ignoresSafeArea()

            // Live drawing canvas
            Canvas { context, size in
                if smoothedPreview.count >= 2 {
                    var path = Path()
                    path.move(to: smoothedPreview[0])
                    for pt in smoothedPreview.dropFirst() {
                        path.addLine(to: pt)
                    }
                    if smoothedPreview.count >= 3 {
                        path.closeSubpath()
                        context.fill(path, with: .color(.cyan.opacity(0.18)))
                    }
                    context.stroke(
                        path,
                        with: .linearGradient(
                            Gradient(colors: [.cyan, .mint, .blue]),
                            startPoint: .zero,
                            endPoint: CGPoint(x: size.width, y: size.height)
                        ),
                        style: StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round)
                    )
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 2)
                    .onChanged { value in
                        if let last = rawPoints.last {
                            if hypot(value.location.x - last.x, value.location.y - last.y) > 5 {
                                rawPoints.append(value.location)
                                smoothedPreview = Self.catmullRomClosedResample(rawPoints, targetCount: 96)
                            }
                        } else {
                            rawPoints = [value.location]
                            hapticsEngine.beginContinuousDrag()
                        }
                        hapticsEngine.updateContinuousDrag(velocityNorm: 0.35)
                    }
                    .onEnded { _ in
                        hapticsEngine.endContinuousDrag()
                        if rawPoints.count >= 6 {
                            commitShape()
                        }
                    }
            )

            // Top instruction & controls bar
            VStack {
                HStack(spacing: 12) {
                    Image(systemName: "scribble.variable")
                        .foregroundStyle(.cyan)
                    Text("Draw a closed loop to cast a custom glass lens")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.white)
                    Spacer()
                    Button("Cancel") {
                        store.isDrawingFreehand = false
                    }
                    .buttonStyle(.glass)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .glassEffect(.regular, in: Capsule())
                .padding(.horizontal, 16)
                .padding(.top, 14)

                Spacer()

                if smoothedPreview.count >= 8 {
                    HStack(spacing: 14) {
                        Button("Clear") {
                            rawPoints.removeAll()
                            smoothedPreview.removeAll()
                        }
                        .buttonStyle(.glass)

                        Button("Create Glass Shape") {
                            commitShape()
                        }
                        .buttonStyle(.glassProminent)
                        .tint(.cyan)
                    }
                    .padding(.bottom, 28)
                }
            }
        }
    }

    private func commitShape() {
        let resampled = Self.catmullRomClosedResample(rawPoints, targetCount: 112)
        guard resampled.count >= 6 else { return }

        let xs = resampled.map(\.x)
        let ys = resampled.map(\.y)
        guard let minX = xs.min(), let maxX = xs.max(), let minY = ys.min(), let maxY = ys.max() else { return }

        let w = max(maxX - minX, 24)
        let h = max(maxY - minY, 24)
        let midX = (minX + maxX) * 0.5
        let midY = (minY + maxY) * 0.5

        // Normalize into [-0.44, 0.44]^2 so SDF JFA padding never clips edges
        let normalized: [CGPoint] = resampled.map { pt in
            CGPoint(
                x: ((pt.x - midX) / w) * 0.88,
                y: ((pt.y - midY) / h) * 0.88
            )
        }

        store.addFreehandShape(points: normalized, aspectRatio: w / h)
        audioEngine.playSpawn()
        hapticsEngine.playTap()
    }

    static func catmullRomClosedResample(_ points: [CGPoint], targetCount: Int) -> [CGPoint] {
        guard points.count >= 4 else { return points }

        // Thin raw stroke first to avoid noisy micro-kinks
        var thinned: [CGPoint] = [points[0]]
        for pt in points.dropFirst() {
            if let last = thinned.last, hypot(pt.x - last.x, pt.y - last.y) >= 12 {
                thinned.append(pt)
            }
        }
        guard thinned.count >= 4 else { return points }

        let n = thinned.count
        let samplesPerSeg = max(2, targetCount / n)
        var out: [CGPoint] = []
        out.reserveCapacity(n * samplesPerSeg)

        for i in 0..<n {
            let p0 = thinned[(i - 1 + n) % n]
            let p1 = thinned[i]
            let p2 = thinned[(i + 1) % n]
            let p3 = thinned[(i + 2) % n]

            for s in 0..<samplesPerSeg {
                let t = CGFloat(s) / CGFloat(samplesPerSeg)
                let t2 = t * t
                let t3 = t2 * t
                let x = 0.5 * ((2 * p1.x) +
                    (-p0.x + p2.x) * t +
                    (2 * p0.x - 5 * p1.x + 4 * p2.x - p3.x) * t2 +
                    (-p0.x + 3 * p1.x - 3 * p2.x + p3.x) * t3)
                let y = 0.5 * ((2 * p1.y) +
                    (-p0.y + p2.y) * t +
                    (2 * p0.y - 5 * p1.y + 4 * p2.y - p3.y) * t2 +
                    (-p0.y + 3 * p1.y - 3 * p2.y + p3.y) * t3)
                out.append(CGPoint(x: x, y: y))
            }
        }
        return out
    }
}
