import SwiftUI
import simd

/// The three live-switchable optical rendering engines.
enum OpticalMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case native = "native"
    case mercury = "mercury"
    case stainedGlass = "stainedGlass"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .native: return "Native"
        case .mercury: return "Mercury"
        case .stainedGlass: return "Stained"
        }
    }

    var fullTitle: String {
        switch self {
        case .native: return "Native Liquid Glass"
        case .mercury: return "Metal Colored Mercury"
        case .stainedGlass: return "Metal Stained Glass"
        }
    }

    var symbolName: String {
        switch self {
        case .native: return "sparkles.rectangle.stack"
        case .mercury: return "drop.halffull"
        case .stainedGlass: return "diamond.inset.filled"
        }
    }
}

/// Official SwiftUI GlassEffectTransition modes for Native mode.
enum NativeTransitionMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case matchedGeometry
    case materialize
    case identity

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .matchedGeometry: return "Matched"
        case .materialize: return "Materialize"
        case .identity: return "Identity"
        }
    }

    var swiftUITransition: GlassEffectTransition {
        switch self {
        case .matchedGeometry: return .matchedGeometry
        case .materialize: return .materialize
        case .identity: return .identity
        }
    }
}

/// Official SwiftUI Glass material variants.
enum NativeGlassVariant: String, Codable, CaseIterable, Identifiable, Sendable {
    case regular
    case clear
    case identity

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .regular: return "Regular"
        case .clear: return "Clear"
        case .identity: return "Identity"
        }
    }
}

/// Configuration specific to Engine A: Native iOS Liquid Glass.
struct NativeGlassConfig: Codable, Equatable, Sendable {
    var containerMergeSpacing: Double = 42.0
    var backlitGelMixing: Bool = false
    var backlitGlowRadius: Double = 30.0
    var backlitGlowOpacity: Double = 0.65
    var transitionMode: NativeTransitionMode = .matchedGeometry
}

/// Curated Index of Refraction presets for Metal optical engines.
enum IORPreset: String, CaseIterable, Identifiable, Sendable {
    case water
    case crownGlass
    case sapphire
    case diamond

    var id: String { rawValue }

    var label: String {
        switch self {
        case .water: return "Water 1.33"
        case .crownGlass: return "Crown 1.52"
        case .sapphire: return "Sapphire 1.77"
        case .diamond: return "Diamond 2.42"
        }
    }

    var value: Double {
        switch self {
        case .water: return 1.33
        case .crownGlass: return 1.52
        case .sapphire: return 1.77
        case .diamond: return 2.42
        }
    }
}

/// Configuration specific to Engine B: Metal Colored Mercury.
struct MercuryGlassConfig: Codable, Equatable, Sendable {
    var mergeRadius: Double = 36.0           // Inverse-mapped to Log-Sum-Exp alpha
    var colorSwirlSharpness: Double = 0.14   // Softmax beta
    var indexOfRefraction: Double = 1.52     // 1.10 ... 2.42
    var chromaticDispersion: Double = 0.28   // 0.0 ... 1.0
    var bevelHeight: Double = 28.0           // Bevel width/dome depth in px
    var glassFrost: Double = 0.08            // 0.0 ... 1.0
    var gyroscopeLighting: Bool = true
    var manualLightAngleDegrees: Double = 45.0
}

/// Configuration specific to Engine C: Metal Stained Glass.
struct StainedGlassConfig: Codable, Equatable, Sendable {
    var opticalDensity: Double = 1.15        // Beer-Lambert absorption strength
    var indexOfRefraction: Double = 1.58     // 1.10 ... 2.42
    var chromaticDispersion: Double = 0.34   // 0.0 ... 1.0
    var bevelHeight: Double = 22.0
    var shadowCausticIntensity: Double = 0.65
    var gyroscopeLighting: Bool = true
    var manualLightAngleDegrees: Double = 45.0
}

/// Codable RGBA color helper shared across SwiftUI and Metal.
struct RGBAColor: Codable, Equatable, Hashable, Sendable {
    var r: Double
    var g: Double
    var b: Double
    var a: Double

    init(r: Double, g: Double, b: Double, a: Double = 1.0) {
        self.r = r
        self.g = g
        self.b = b
        self.a = a
    }

    var swiftUIColor: Color {
        Color(.sRGB, red: r, green: g, blue: b, opacity: a)
    }

    var simd4: SIMD4<Float> {
        SIMD4<Float>(Float(r), Float(g), Float(b), Float(a))
    }

    static let clearWhite = RGBAColor(r: 0.96, g: 0.98, b: 1.0, a: 0.18)
    static let cyan = RGBAColor(r: 0.12, g: 0.84, b: 0.98, a: 1.0)
    static let magenta = RGBAColor(r: 0.98, g: 0.22, b: 0.68, a: 1.0)
    static let electricBlue = RGBAColor(r: 0.20, g: 0.48, b: 1.0, a: 1.0)
    static let amber = RGBAColor(r: 1.0, g: 0.64, b: 0.14, a: 1.0)
    static let emerald = RGBAColor(r: 0.14, g: 0.90, b: 0.56, a: 1.0)
    static let violet = RGBAColor(r: 0.64, g: 0.30, b: 1.0, a: 1.0)
    static let ruby = RGBAColor(r: 0.96, g: 0.18, b: 0.28, a: 1.0)
    static let pureBlack = RGBAColor(r: 0.0, g: 0.0, b: 0.0, a: 1.0)
    static let pureWhite = RGBAColor(r: 1.0, g: 1.0, b: 1.0, a: 1.0)

    static let presets: [(name: String, color: RGBAColor)] = [
        ("Crystal", .clearWhite),
        ("Cyan", .cyan),
        ("Electric Blue", .electricBlue),
        ("Violet", .violet),
        ("Magenta", .magenta),
        ("Ruby", .ruby),
        ("Amber", .amber),
        ("Emerald", .emerald)
    ]
}
