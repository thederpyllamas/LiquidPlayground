import Foundation
import CoreGraphics

/// Geometric primitives and custom freehand shape kind.
enum ShapeKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case circle
    case capsule
    case roundedRect
    case squircle
    case polygon
    case star
    case ring
    case heart
    case organicBlob
    case customDrawn

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .circle: return "Circle"
        case .capsule: return "Capsule"
        case .roundedRect: return "Rounded Rect"
        case .squircle: return "Squircle"
        case .polygon: return "Polygon"
        case .star: return "Star"
        case .ring: return "Ring"
        case .heart: return "Heart"
        case .organicBlob: return "Organic Blob"
        case .customDrawn: return "Freehand"
        }
    }

    var symbolName: String {
        switch self {
        case .circle: return "circle.fill"
        case .capsule: return "capsule.fill"
        case .roundedRect: return "rectangle.roundedtop.fill"
        case .squircle: return "app.fill"
        case .polygon: return "hexagon.fill"
        case .star: return "star.fill"
        case .ring: return "circle.circle.fill"
        case .heart: return "heart.fill"
        case .organicBlob: return "seal.fill"
        case .customDrawn: return "scribble.variable"
        }
    }
}

/// Interactive Native-style UI Fidget Widgets.
enum WidgetKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case floatingNavBar
    case segmentedScrubber
    case expandableFABCluster
    case magnifierLoupe
    case buttonTrio

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .floatingNavBar: return "Floating Nav Bar"
        case .segmentedScrubber: return "Glass Scrubber"
        case .expandableFABCluster: return "Morphing FAB"
        case .magnifierLoupe: return "Magnifier Loupe"
        case .buttonTrio: return "Glass Button Trio"
        }
    }

    var symbolName: String {
        switch self {
        case .floatingNavBar: return "dock.rectangle"
        case .segmentedScrubber: return "slider.horizontal.3"
        case .expandableFABCluster: return "plus.circle.fill"
        case .magnifierLoupe: return "magnifyingglass.circle.fill"
        case .buttonTrio: return "rectangle.3.group.fill"
        }
    }
}

/// Glass typography or SF Symbol badge configuration.
struct BadgeConfig: Codable, Equatable, Hashable, Sendable {
    var text: String = "Liquid"
    var symbolName: String = "sparkles"
    var showsSymbol: Bool = true
    var showsText: Bool = true
}

/// High-level element discriminator.
enum ElementKind: Codable, Equatable, Hashable, Sendable {
    case shape(ShapeKind)
    case badge(BadgeConfig)
    case widget(WidgetKind)

    var displayName: String {
        switch self {
        case .shape(let s): return s.displayName
        case .badge(let b): return b.text.isEmpty ? "Symbol Badge" : b.text
        case .widget(let w): return w.displayName
        }
    }

    var isWidget: Bool {
        if case .widget = self { return true }
        return false
    }
}

/// Configurable geometry parameters for shapes.
struct ShapeParameters: Codable, Equatable, Hashable, Sendable {
    var cornerRadiusRatio: Double = 0.25   // Relative to min half-extent
    var polygonSides: Int = 6              // 3...12
    var starPoints: Int = 5                // 3...16
    var starInnerRatio: Double = 0.46      // 0.2...0.85
    var ringThicknessRatio: Double = 0.34  // 0.12...0.7
    var blobLobes: Int = 5                 // 3...9
    var blobWaviness: Double = 0.16        // 0.05...0.38
    var customShapeID: UUID? = nil
}

/// Persisted interactive state for fidget widgets.
struct WidgetState: Codable, Equatable, Hashable, Sendable {
    var navItemCount: Int = 4              // 3...5
    var navIcons: [String] = ["house.fill", "sparkles", "waveform", "gearshape.fill", "star.fill"]
    var navLabels: [String] = ["Home", "Glass", "Audio", "Tune", "Favs"]
    var activeTabIndex: Int = 1
    var continuousTabProgress: Double = 1.0 // Smooth 0...(count-1)
    var sliderValue: Double = 0.52         // 0...1 for scrubber
    var segmentLabels: [String] = ["Soft", "Prism", "Fluid"]
    var activeSegment: Int = 1
    var isExpanded: Bool = false
    var expandProgress: Double = 0.0       // 0...1 animated morph
    var fabSatelliteIcons: [String] = ["wand.and.stars", "camera.filters", "waveform", "drop.fill"]
    var buttonLabels: [String] = ["Pulse", "Refract", "Glow"]
    var activeButtonIndex: Int? = nil
}

/// Normalized freehand drawn closed path stored with its GPU JFA slot index.
struct CustomDrawnShape: Codable, Equatable, Identifiable, Hashable, Sendable {
    var id: UUID = UUID()
    var name: String = "Custom Shape"
    /// Closed loop points normalized in [-0.46, 0.46] around origin (0, 0).
    var normalizedPoints: [CGPoint]
    var aspectRatio: Double = 1.0
}

/// Unified interactive glass element shared across Native, Mercury, and Stained Glass modes.
struct GlassElement: Codable, Identifiable, Equatable, Hashable, Sendable {
    var id: UUID = UUID()
    /// Normalized [0, 1] x [0, 1] position within the current canvas bounds.
    var normalizedCenter: CGPoint
    /// Base logical size at scale = 1.0.
    var baseSize: CGSize
    var scale: Double = 1.0
    var rotationDegrees: Double = 0.0
    var zIndex: Int = 0
    var isLocked: Bool = false

    var kind: ElementKind
    var shapeParams: ShapeParameters = ShapeParameters()
    var widgetState: WidgetState = WidgetState()

    // Optical & Native Glass Properties
    var glassVariant: NativeGlassVariant = .regular
    var isInteractive: Bool = true
    var tintColor: RGBAColor = .cyan
    var tintOpacity: Double = 0.42
    var unionGroupID: String? = nil
    var separateLayerPlane: Bool = false
    var opticalDensityMultiplier: Double = 1.0
    var bevelMultiplier: Double = 1.0

    // Transient physics velocity (normalized units per second); skipped from equality noise if needed
    var velocityX: Double = 0.0
    var velocityY: Double = 0.0

    var effectiveSize: CGSize {
        CGSize(width: baseSize.width * scale, height: baseSize.height * scale)
    }

    func screenCenter(in canvasSize: CGSize) -> CGPoint {
        let marginX = min(44.0, canvasSize.width * 0.08)
        let marginY = min(44.0, canvasSize.height * 0.08)
        let x = normalizedCenter.x * canvasSize.width
        let y = normalizedCenter.y * canvasSize.height
        return CGPoint(
            x: min(max(x, marginX), max(marginX, canvasSize.width - marginX)),
            y: min(max(y, marginY), max(marginY, canvasSize.height - marginY))
        )
    }

    mutating func setScreenCenter(_ point: CGPoint, in canvasSize: CGSize) {
        guard canvasSize.width > 1, canvasSize.height > 1 else { return }
        let marginX = min(32.0, canvasSize.width * 0.06)
        let marginY = min(32.0, canvasSize.height * 0.06)
        let clampedX = min(max(point.x, marginX), canvasSize.width - marginX)
        let clampedY = min(max(point.y, marginY), canvasSize.height - marginY)
        normalizedCenter = CGPoint(
            x: clampedX / canvasSize.width,
            y: clampedY / canvasSize.height
        )
    }

    static func makeDefault(
        kind: ElementKind,
        at normalizedCenter: CGPoint = CGPoint(x: 0.5, y: 0.5),
        zIndex: Int = 0,
        tint: RGBAColor = .cyan,
        customShapeID: UUID? = nil
    ) -> GlassElement {
        var params = ShapeParameters()
        params.customShapeID = customShapeID

        let baseSize: CGSize
        var variant: NativeGlassVariant = .regular
        var tintOpacity = 0.42

        switch kind {
        case .shape(let shape):
            switch shape {
            case .capsule:
                baseSize = CGSize(width: 176, height: 84)
            case .roundedRect:
                baseSize = CGSize(width: 136, height: 112)
            case .customDrawn:
                baseSize = CGSize(width: 150, height: 150)
            default:
                baseSize = CGSize(width: 126, height: 126)
            }
        case .badge:
            baseSize = CGSize(width: 164, height: 58)
        case .widget(let widget):
            switch widget {
            case .floatingNavBar:
                baseSize = CGSize(width: 288, height: 64)
            case .segmentedScrubber:
                baseSize = CGSize(width: 264, height: 76)
            case .expandableFABCluster:
                baseSize = CGSize(width: 68, height: 68)
            case .magnifierLoupe:
                baseSize = CGSize(width: 138, height: 138)
                variant = .clear
                tintOpacity = 0.05
            case .buttonTrio:
                baseSize = CGSize(width: 274, height: 60)
            }
        }

        return GlassElement(
            normalizedCenter: normalizedCenter,
            baseSize: baseSize,
            zIndex: zIndex,
            kind: kind,
            shapeParams: params,
            glassVariant: variant,
            tintColor: tint,
            tintOpacity: tintOpacity
        )
    }
}
