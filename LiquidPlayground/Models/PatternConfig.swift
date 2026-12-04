import Foundation
import CoreGraphics

enum BackdropSource: String, Codable, CaseIterable, Identifiable, Sendable {
    case pattern
    case photo

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .pattern: return "Geometric Pattern"
        case .photo: return "Custom Photo"
        }
    }
}

/// Minimum 11 procedural Metal geometric pattern generators.
enum PatternGenerator: String, Codable, CaseIterable, Identifiable, Sendable {
    case refractionGrid
    case microDotMatrix
    case waveStripes
    case concentricRipples
    case hexHoneycomb
    case isometricBlocks
    case truchetTiles
    case voronoiMosaic
    case spirographMandala
    case moireSunburst
    case meshGradient

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .refractionGrid: return "Refraction Grid"
        case .microDotMatrix: return "Micro-Dot Matrix"
        case .waveStripes: return "Wave Stripes"
        case .concentricRipples: return "Concentric Ripples"
        case .hexHoneycomb: return "Hex Honeycomb"
        case .isometricBlocks: return "Isometric Cubes"
        case .truchetTiles: return "Truchet Maze"
        case .voronoiMosaic: return "Voronoi Mosaic"
        case .spirographMandala: return "Spirograph Mandala"
        case .moireSunburst: return "Moiré Sunburst"
        case .meshGradient: return "Mesh Gradient"
        }
    }

    var symbolName: String {
        switch self {
        case .refractionGrid: return "checkerboard.rectangle"
        case .microDotMatrix: return "circle.grid.3x3.fill"
        case .waveStripes: return "water.waves"
        case .concentricRipples: return "dot.radiowaves.left.and.right"
        case .hexHoneycomb: return "hexagon.fill"
        case .isometricBlocks: return "cube.fill"
        case .truchetTiles: return "scribble"
        case .voronoiMosaic: return "square.grid.2x2.fill"
        case .spirographMandala: return "sun.max.fill"
        case .moireSunburst: return "rays"
        case .meshGradient: return "paintpalette.fill"
        }
    }

    var shaderIndex: Int32 {
        switch self {
        case .refractionGrid: return 0
        case .microDotMatrix: return 1
        case .waveStripes: return 2
        case .concentricRipples: return 3
        case .hexHoneycomb: return 4
        case .isometricBlocks: return 5
        case .truchetTiles: return 6
        case .voronoiMosaic: return 7
        case .spirographMandala: return 8
        case .moireSunburst: return 9
        case .meshGradient: return 10
        }
    }
}

enum PatternMotionStyle: String, Codable, CaseIterable, Identifiable, Sendable {
    case linearScroll
    case orbit
    case breathe
    case rotate
    case hueCycle

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .linearScroll: return "Scroll"
        case .orbit: return "Orbit"
        case .breathe: return "Breathe"
        case .rotate: return "Rotate"
        case .hueCycle: return "Hue Cycle"
        }
    }

    var shaderIndex: Int32 {
        switch self {
        case .linearScroll: return 0
        case .orbit: return 1
        case .breathe: return 2
        case .rotate: return 3
        case .hueCycle: return 4
        }
    }
}

struct PatternPalettePreset: Identifiable, Sendable {
    let id: String
    let name: String
    let colors: [RGBAColor]
    let pureBlackOLED: Bool

    static let all: [PatternPalettePreset] = [
        PatternPalettePreset(
            id: "oledNeon",
            name: "OLED Neon",
            colors: [.cyan, .magenta, .electricBlue, .amber],
            pureBlackOLED: true
        ),
        PatternPalettePreset(
            id: "monochrome",
            name: "Monochrome Optical",
            colors: [.pureWhite, RGBAColor(r: 0.65, g: 0.68, b: 0.74), .pureBlack],
            pureBlackOLED: true
        ),
        PatternPalettePreset(
            id: "liquidPrism",
            name: "Liquid Prism",
            colors: [.ruby, .amber, .emerald, .cyan, .violet],
            pureBlackOLED: false
        ),
        PatternPalettePreset(
            id: "cyberVapor",
            name: "Cyber Vapor",
            colors: [RGBAColor(r: 0.06, g: 0.96, b: 0.88), .magenta, .violet],
            pureBlackOLED: true
        ),
        PatternPalettePreset(
            id: "warmSunset",
            name: "Warm Sunset",
            colors: [.ruby, .amber, RGBAColor(r: 1.0, g: 0.86, b: 0.36), .magenta],
            pureBlackOLED: false
        ),
        PatternPalettePreset(
            id: "deepOcean",
            name: "Deep Ocean",
            colors: [RGBAColor(r: 0.04, g: 0.14, b: 0.36), .electricBlue, .cyan, .emerald],
            pureBlackOLED: true
        )
    ]
}

struct PatternConfig: Codable, Equatable, Sendable {
    var generator: PatternGenerator = .refractionGrid
    var isAnimated: Bool = true
    var isPlaying: Bool = true
    var scrubPhase: Double = 0.0

    // Geometry
    var tileScale: Double = 1.0          // 0.3 ... 3.0
    var strokeWidth: Double = 0.18       // 0.02 ... 0.85
    var density: Double = 0.5            // 0.1 ... 1.0
    var rotationDegrees: Double = 0.0    // -180 ... 180
    var symmetryFold: Int = 6            // 3 ... 16
    var warpAmplitude: Double = 0.25     // 0.0 ... 1.0
    var warpFrequency: Double = 2.0      // 0.5 ... 6.0
    var cornerSoftness: Double = 0.15    // 0.0 ... 1.0

    // Color & OLED
    var palette: [RGBAColor] = PatternPalettePreset.all[0].colors
    var pureBlackOLED: Bool = true
    var brightness: Double = 1.0         // 0.2 ... 1.6
    var contrast: Double = 1.05          // 0.5 ... 2.0
    var saturation: Double = 1.1         // 0.0 ... 2.0

    // Animation
    var speed: Double = 1.0              // 0.1 ... 4.0
    var flowAngleDegrees: Double = 35.0  // 0 ... 360
    var motionStyle: PatternMotionStyle = .linearScroll
    var touchRippleEnabled: Bool = true

    var seed: UInt32 = 4217
    var presetName: String? = "OLED Refraction"
}

struct NamedPatternPreset: Codable, Identifiable, Equatable, Sendable {
    var id: UUID = UUID()
    var name: String
    var config: PatternConfig
}

/// Non-destructive full-screen crop metadata for a specific orientation.
struct CropTransform: Codable, Equatable, Sendable {
    var zoom: Double = 1.0                  // 1.0 (aspect fill) ... 6.0
    var normalizedOffset: CGSize = .zero    // Normalized relative to viewport size
    var quarterTurns: Int = 0               // 0, 1, 2, 3
    var straightenDegrees: Double = 0.0     // -45 ... +45
    var flipHorizontal: Bool = false
    var flipVertical: Bool = false
    var showRuleOfThirds: Bool = true

    var totalRotationRadians: Double {
        (Double(quarterTurns) * 90.0 + straightenDegrees) * .pi / 180.0
    }
}

struct ImageFinishingConfig: Codable, Equatable, Sendable {
    var blur: Double = 0.0          // 0 ... 1
    var brightness: Double = 0.0    // -0.6 ... +0.4
    var contrast: Double = 1.0      // 0.5 ... 1.8
    var saturation: Double = 1.0    // 0.0 ... 2.0
}

struct PhotoBackdropState: Codable, Equatable, Sendable {
    var photoID: UUID? = nil
    var portraitCrop: CropTransform = CropTransform()
    var landscapeCrop: CropTransform = CropTransform()
    var finishing: ImageFinishingConfig = ImageFinishingConfig()
}
