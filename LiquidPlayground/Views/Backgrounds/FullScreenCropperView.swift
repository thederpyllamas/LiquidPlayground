import SwiftUI
import UIKit

/// Dedicated interactive full-screen image cropper supporting Portrait & Landscape masks,
/// pinch-to-zoom (aspect-fill up to 6x), clamped pan (zero black gaps), 90° + fine straighten, and H/V flip.
struct FullScreenCropperView: View {
    let sourceImage: UIImage
    let initialIsLandscape: Bool
    let portraitInitialTransform: CropTransform
    let landscapeInitialTransform: CropTransform
    let onCommit: (_ portraitTransform: CropTransform, _ landscapeTransform: CropTransform, _ portraitImage: UIImage, _ landscapeImage: UIImage) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.displayScale) private var displayScale

    @State private var previewLandscape: Bool = false
    @State private var portraitTransform: CropTransform
    @State private var landscapeTransform: CropTransform

    @State private var baseDragOffset: CGSize? = nil
    @State private var basePinchZoom: Double? = nil

    init(
        sourceImage: UIImage,
        initialIsLandscape: Bool,
        portraitInitialTransform: CropTransform,
        landscapeInitialTransform: CropTransform,
        onCommit: @escaping (CropTransform, CropTransform, UIImage, UIImage) -> Void
    ) {
        self.sourceImage = sourceImage
        self.initialIsLandscape = initialIsLandscape
        self.portraitInitialTransform = portraitInitialTransform
        self.landscapeInitialTransform = landscapeInitialTransform
        self.onCommit = onCommit
        _previewLandscape = State(initialValue: initialIsLandscape)
        _portraitTransform = State(initialValue: portraitInitialTransform)
        _landscapeTransform = State(initialValue: landscapeInitialTransform)
    }

    private var activeBinding: Binding<CropTransform> {
        previewLandscape ? $landscapeTransform : $portraitTransform
    }

    private var activeTransform: CropTransform {
        previewLandscape ? landscapeTransform : portraitTransform
    }

    var body: some View {
        GeometryReader { geo in
            let screenBounds = geo.size
            let targetAspect = previewLandscape
                ? max(screenBounds.width, screenBounds.height) / max(min(screenBounds.width, screenBounds.height), 1)
                : min(screenBounds.width, screenBounds.height) / max(max(screenBounds.width, screenBounds.height), 1)

            let maskSize = fittedMaskSize(in: CGSize(width: screenBounds.width - 36, height: screenBounds.height - 230), aspect: targetAspect)

            ZStack {
                Color.black.ignoresSafeArea()

                // Cropping Viewport Mask
                ZStack {
                    Image(uiImage: sourceImage)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: maskSize.width, height: maskSize.height)
                        .scaleEffect(
                            x: activeTransform.flipHorizontal ? -activeTransform.zoom : activeTransform.zoom,
                            y: activeTransform.flipVertical ? -activeTransform.zoom : activeTransform.zoom
                        )
                        .rotationEffect(.radians(activeTransform.totalRotationRadians))
                        .offset(
                            x: activeTransform.normalizedOffset.width * maskSize.width,
                            y: activeTransform.normalizedOffset.height * maskSize.height
                        )
                        .frame(width: maskSize.width, height: maskSize.height)
                        .clipped()

                    if activeTransform.showRuleOfThirds {
                        RuleOfThirdsGridOverlay()
                            .stroke(.white.opacity(0.35), lineWidth: 0.75)
                            .frame(width: maskSize.width, height: maskSize.height)
                    }

                    RoundedRectangle(cornerRadius: 14)
                        .strokeBorder(.white.opacity(0.85), lineWidth: 1.5)
                        .frame(width: maskSize.width, height: maskSize.height)
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture()
                        .onChanged { value in
                            if baseDragOffset == nil {
                                baseDragOffset = activeTransform.normalizedOffset
                            }
                            let start = baseDragOffset ?? .zero
                            let rawNorm = CGSize(
                                width: start.width + value.translation.width / max(maskSize.width, 1),
                                height: start.height + value.translation.height / max(maskSize.height, 1)
                            )
                            activeBinding.wrappedValue.normalizedOffset = clampedNormalizedOffset(
                                rawNorm,
                                transform: activeTransform,
                                maskSize: maskSize
                            )
                        }
                        .onEnded { _ in
                            baseDragOffset = nil
                        }
                )
                .simultaneousGesture(
                    MagnifyGesture()
                        .onChanged { value in
                            if basePinchZoom == nil {
                                basePinchZoom = activeTransform.zoom
                            }
                            let startZoom = basePinchZoom ?? activeTransform.zoom
                            let newZoom = min(max(startZoom * value.magnification, 1.0), 6.0)
                            activeBinding.wrappedValue.zoom = newZoom
                            activeBinding.wrappedValue.normalizedOffset = clampedNormalizedOffset(
                                activeTransform.normalizedOffset,
                                transform: activeBinding.wrappedValue,
                                maskSize: maskSize
                            )
                        }
                        .onEnded { _ in
                            basePinchZoom = nil
                        }
                )

                // Top & Bottom Floating Crop Controls
                VStack {
                    HStack {
                        Button("Cancel") { dismiss() }
                            .buttonStyle(.glass)

                        Spacer()

                        Picker("Mask Orientation", selection: $previewLandscape) {
                            Text("Portrait").tag(false)
                            Text("Landscape").tag(true)
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 190)

                        Spacer()

                        Button("Apply") {
                            let portSize = portraitRenderPixelSize(screenBounds: screenBounds)
                            let landSize = CGSize(width: portSize.height, height: portSize.width)
                            let portImg = renderCroppedImage(transform: portraitTransform, outputPixelSize: portSize)
                            let landImg = renderCroppedImage(transform: landscapeTransform, outputPixelSize: landSize)
                            onCommit(portraitTransform, landscapeTransform, portImg, landImg)
                            dismiss()
                        }
                        .buttonStyle(.glassProminent)
                        .tint(.cyan)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)

                    Spacer()

                    VStack(spacing: 10) {
                        HStack(spacing: 10) {
                            Text("Straighten")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.white.opacity(0.8))
                            Slider(value: Binding(
                                get: { activeTransform.straightenDegrees },
                                set: {
                                    activeBinding.wrappedValue.straightenDegrees = $0
                                    activeBinding.wrappedValue.normalizedOffset = clampedNormalizedOffset(
                                        activeTransform.normalizedOffset,
                                        transform: activeBinding.wrappedValue,
                                        maskSize: maskSize
                                    )
                                }
                            ), in: -45...45)
                            Text(String(format: "%.0f°", activeTransform.straightenDegrees))
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.white)
                                .frame(width: 38, alignment: .trailing)
                        }

                        HStack(spacing: 12) {
                            Button {
                                activeBinding.wrappedValue.quarterTurns = (activeTransform.quarterTurns + 1) % 4
                                activeBinding.wrappedValue.normalizedOffset = clampedNormalizedOffset(
                                    activeTransform.normalizedOffset,
                                    transform: activeBinding.wrappedValue,
                                    maskSize: maskSize
                                )
                            } label: {
                                Label("90°", systemImage: "rotate.right")
                            }
                            .buttonStyle(.glass)

                            Button {
                                activeBinding.wrappedValue.flipHorizontal.toggle()
                            } label: {
                                Image(systemName: "arrow.left.and.right.righttriangle.left.righttriangle.right")
                            }
                            .buttonStyle(.glass)

                            Button {
                                activeBinding.wrappedValue.flipVertical.toggle()
                            } label: {
                                Image(systemName: "arrow.up.and.down.righttriangle.up.righttriangle.down")
                            }
                            .buttonStyle(.glass)

                            Button {
                                activeBinding.wrappedValue.showRuleOfThirds.toggle()
                            } label: {
                                Image(systemName: "grid")
                            }
                            .buttonStyle(.glass)

                            Spacer()

                            Button("Reset Fit") {
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                                    activeBinding.wrappedValue = CropTransform()
                                }
                            }
                            .buttonStyle(.glass)
                        }
                        .font(.caption.weight(.semibold))
                    }
                    .padding(14)
                    .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 20))
                    .padding(.horizontal, 14)
                    .padding(.bottom, 12)
                }
            }
        }
    }

    private func fittedMaskSize(in container: CGSize, aspect: CGFloat) -> CGSize {
        let safeW = max(container.width, 120)
        let safeH = max(container.height, 120)
        if safeW / safeH > aspect {
            return CGSize(width: safeH * aspect, height: safeH)
        } else {
            return CGSize(width: safeW, height: safeW / aspect)
        }
    }

    /// Clamps pan offset so the zoomed/rotated image always covers 100% of the mask (zero black borders).
    private func clampedNormalizedOffset(
        _ norm: CGSize,
        transform: CropTransform,
        maskSize: CGSize
    ) -> CGSize {
        let imgAspect = sourceImage.size.width / max(sourceImage.size.height, 1)
        let maskAspect = maskSize.width / max(maskSize.height, 1)

        // Aspect-fill size of unrotated image in mask coordinates
        let fillW: CGFloat = imgAspect > maskAspect ? maskSize.height * imgAspect : maskSize.width
        let fillH: CGFloat = imgAspect > maskAspect ? maskSize.height : maskSize.width / imgAspect

        let scaledW = fillW * transform.zoom
        let scaledH = fillH * transform.zoom

        // Conservative bound factoring rotation angle
        let theta = abs(transform.totalRotationRadians)
        let cosT = abs(cos(theta))
        let sinT = abs(sin(theta))
        let requiredW = maskSize.width * cosT + maskSize.height * sinT
        let requiredH = maskSize.width * sinT + maskSize.height * cosT

        let maxOffsetX = max(0, (scaledW - min(scaledW, requiredW)) * 0.5) / max(maskSize.width, 1)
        let maxOffsetY = max(0, (scaledH - min(scaledH, requiredH)) * 0.5) / max(maskSize.height, 1)

        return CGSize(
            width: min(max(norm.width, -maxOffsetX), maxOffsetX),
            height: min(max(norm.height, -maxOffsetY), maxOffsetY)
        )
    }

    private func portraitRenderPixelSize(screenBounds: CGSize) -> CGSize {
        let scale = max(displayScale, 2.0)
        let shortSide = min(screenBounds.width, screenBounds.height) * scale
        let longSide = max(screenBounds.width, screenBounds.height) * scale
        return CGSize(width: max(shortSide, 1170), height: max(longSide, 2532))
    }

    private func renderCroppedImage(transform: CropTransform, outputPixelSize: CGSize) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true

        let renderer = UIGraphicsImageRenderer(size: outputPixelSize, format: format)
        return renderer.image { ctx in
            let cg = ctx.cgContext
            cg.setFillColor(UIColor.black.cgColor)
            cg.fill(CGRect(origin: .zero, size: outputPixelSize))

            let imgAspect = sourceImage.size.width / max(sourceImage.size.height, 1)
            let outAspect = outputPixelSize.width / max(outputPixelSize.height, 1)
            let drawW: CGFloat = imgAspect > outAspect ? outputPixelSize.height * imgAspect : outputPixelSize.width
            let drawH: CGFloat = imgAspect > outAspect ? outputPixelSize.height : outputPixelSize.width / imgAspect

            cg.saveGState()
            cg.translateBy(
                x: outputPixelSize.width * 0.5 + transform.normalizedOffset.width * outputPixelSize.width,
                y: outputPixelSize.height * 0.5 + transform.normalizedOffset.height * outputPixelSize.height
            )
            cg.rotate(by: transform.totalRotationRadians)
            cg.scaleBy(
                x: (transform.flipHorizontal ? -1.0 : 1.0) * transform.zoom,
                y: (transform.flipVertical ? -1.0 : 1.0) * transform.zoom
            )
            sourceImage.draw(in: CGRect(x: -drawW * 0.5, y: -drawH * 0.5, width: drawW, height: drawH))
            cg.restoreGState()
        }
    }
}

private struct RuleOfThirdsGridOverlay: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        for i in 1...2 {
            let x = rect.minX + rect.width * CGFloat(i) / 3.0
            let y = rect.minY + rect.height * CGFloat(i) / 3.0
            path.move(to: CGPoint(x: x, y: rect.minY))
            path.addLine(to: CGPoint(x: x, y: rect.maxY))
            path.move(to: CGPoint(x: rect.minX, y: y))
            path.addLine(to: CGPoint(x: rect.maxX, y: y))
        }
        return path
    }
}
