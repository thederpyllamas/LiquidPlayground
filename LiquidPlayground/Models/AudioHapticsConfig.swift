import Foundation

enum SynthWaveform: String, Codable, CaseIterable, Identifiable, Sendable {
    case sine
    case triangle
    case sawtooth
    case square
    case pulse
    case crystalFMBell
    case warmPluck
    case liquidWhoosh

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .sine: return "Pure Sine"
        case .triangle: return "Soft Triangle"
        case .sawtooth: return "Rich Sawtooth"
        case .square: return "Hollow Square"
        case .pulse: return "Variable Pulse"
        case .crystalFMBell: return "Crystal FM Bell"
        case .warmPluck: return "Warm Pluck"
        case .liquidWhoosh: return "Liquid Whoosh"
        }
    }

    var dspIndex: Int32 {
        switch self {
        case .sine: return 0
        case .triangle: return 1
        case .sawtooth: return 2
        case .square: return 3
        case .pulse: return 4
        case .crystalFMBell: return 5
        case .warmPluck: return 6
        case .liquidWhoosh: return 7
        }
    }
}

enum PitchMappingAxis: String, Codable, CaseIterable, Identifiable, Sendable {
    case xPitchYFilter
    case yPitchXFilter
    case radialDistance

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .xPitchYFilter: return "X = Pitch / Y = Filter"
        case .yPitchXFilter: return "Y = Pitch / X = Filter"
        case .radialDistance: return "Radial Center Distance"
        }
    }
}

enum MusicalScale: String, Codable, CaseIterable, Identifiable, Sendable {
    case continuous
    case majorPentatonic
    case minorPentatonic
    case lydian
    case dorian
    case wholeTone
    case hirajoshi
    case chromatic

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .continuous: return "Continuous Theremin"
        case .majorPentatonic: return "Major Pentatonic"
        case .minorPentatonic: return "Minor Pentatonic"
        case .lydian: return "Lydian"
        case .dorian: return "Dorian"
        case .wholeTone: return "Whole Tone"
        case .hirajoshi: return "Japanese Hirajoshi"
        case .chromatic: return "Chromatic"
        }
    }

    /// Semitone intervals within an octave.
    var intervals: [Int] {
        switch self {
        case .continuous: return []
        case .majorPentatonic: return [0, 2, 4, 7, 9]
        case .minorPentatonic: return [0, 3, 5, 7, 10]
        case .lydian: return [0, 2, 4, 6, 7, 9, 11]
        case .dorian: return [0, 2, 3, 5, 7, 9, 10]
        case .wholeTone: return [0, 2, 4, 6, 8, 10]
        case .hirajoshi: return [0, 2, 3, 7, 8]
        case .chromatic: return Array(0..<12)
        }
    }
}

enum AudioPreset: String, Codable, CaseIterable, Identifiable, Sendable {
    case liquidCrystal
    case analogWarmth
    case waterDroplets
    case zenSingingBowl
    case retroChiptune
    case custom
    case muted

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .liquidCrystal: return "Liquid Crystal"
        case .analogWarmth: return "Analog Warmth"
        case .waterDroplets: return "Water Droplets"
        case .zenSingingBowl: return "Zen Singing Bowl"
        case .retroChiptune: return "Retro Chiptune"
        case .custom: return "Custom"
        case .muted: return "Muted"
        }
    }
}

struct AudioConfig: Codable, Equatable, Sendable {
    var isEnabled: Bool = true
    var masterVolume: Double = 0.72
    var mixWithBackgroundMusic: Bool = true

    var waveform: SynthWaveform = .crystalFMBell
    var fmHarmonicRatio: Double = 2.76
    var pulseWidth: Double = 0.35

    var mappingAxis: PitchMappingAxis = .xPitchYFilter
    var scale: MusicalScale = .majorPentatonic
    var baseMidiNote: Int = 60         // C4 (range C3=48 ... C6=84)
    var octaveSpan: Int = 2            // 1 ... 3
    var portamentoMs: Double = 38.0    // 0 ... 250 ms

    var attackMs: Double = 14.0
    var releaseMs: Double = 160.0
    var filterCutoff: Double = 2800.0  // 180 ... 12000 Hz
    var filterResonance: Double = 0.35 // 0.05 ... 0.92
    var reverbMix: Double = 0.28       // 0 ... 1
    var delayMix: Double = 0.14        // 0 ... 1

    var preset: AudioPreset = .liquidCrystal

    static func applyingPreset(_ preset: AudioPreset, current: AudioConfig) -> AudioConfig {
        var cfg = current
        cfg.preset = preset
        switch preset {
        case .liquidCrystal:
            cfg.isEnabled = true
            cfg.waveform = .crystalFMBell
            cfg.fmHarmonicRatio = 2.76
            cfg.scale = .majorPentatonic
            cfg.baseMidiNote = 60
            cfg.octaveSpan = 2
            cfg.portamentoMs = 35
            cfg.filterCutoff = 4200
            cfg.filterResonance = 0.30
            cfg.reverbMix = 0.32
            cfg.delayMix = 0.16
        case .analogWarmth:
            cfg.isEnabled = true
            cfg.waveform = .sawtooth
            cfg.scale = .dorian
            cfg.baseMidiNote = 48
            cfg.octaveSpan = 2
            cfg.portamentoMs = 65
            cfg.filterCutoff = 1650
            cfg.filterResonance = 0.48
            cfg.reverbMix = 0.24
            cfg.delayMix = 0.12
        case .waterDroplets:
            cfg.isEnabled = true
            cfg.waveform = .sine
            cfg.scale = .hirajoshi
            cfg.baseMidiNote = 64
            cfg.octaveSpan = 2
            cfg.portamentoMs = 18
            cfg.filterCutoff = 3400
            cfg.filterResonance = 0.40
            cfg.reverbMix = 0.42
            cfg.delayMix = 0.24
        case .zenSingingBowl:
            cfg.isEnabled = true
            cfg.waveform = .crystalFMBell
            cfg.fmHarmonicRatio = 3.0
            cfg.scale = .wholeTone
            cfg.baseMidiNote = 53
            cfg.octaveSpan = 1
            cfg.portamentoMs = 95
            cfg.attackMs = 45
            cfg.releaseMs = 420
            cfg.filterCutoff = 2200
            cfg.filterResonance = 0.22
            cfg.reverbMix = 0.58
            cfg.delayMix = 0.18
        case .retroChiptune:
            cfg.isEnabled = true
            cfg.waveform = .pulse
            cfg.pulseWidth = 0.25
            cfg.scale = .minorPentatonic
            cfg.baseMidiNote = 60
            cfg.octaveSpan = 2
            cfg.portamentoMs = 6
            cfg.filterCutoff = 6800
            cfg.filterResonance = 0.18
            cfg.reverbMix = 0.08
            cfg.delayMix = 0.14
        case .custom:
            break
        case .muted:
            cfg.isEnabled = false
        }
        return cfg
    }
}

enum HapticsPreset: String, Codable, CaseIterable, Identifiable, Sendable {
    case off
    case subtleSilk
    case crispGlass
    case liquidHeavy
    case custom

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .off: return "Off"
        case .subtleSilk: return "Subtle Silk"
        case .crispGlass: return "Crisp Glass"
        case .liquidHeavy: return "Liquid Heavy"
        case .custom: return "Custom"
        }
    }
}

struct HapticsConfig: Codable, Equatable, Sendable {
    var isEnabled: Bool = true
    var globalIntensity: Double = 0.78
    var globalSharpness: Double = 0.65

    var tapEnabled: Bool = true
    var continuousDragEnabled: Bool = true
    var detentsEnabled: Bool = true
    var overlapEnabled: Bool = true
    var rotationSnapEnabled: Bool = true

    var preset: HapticsPreset = .crispGlass

    static func applyingPreset(_ preset: HapticsPreset, current: HapticsConfig) -> HapticsConfig {
        var cfg = current
        cfg.preset = preset
        switch preset {
        case .off:
            cfg.isEnabled = false
        case .subtleSilk:
            cfg.isEnabled = true
            cfg.globalIntensity = 0.45
            cfg.globalSharpness = 0.30
            cfg.tapEnabled = true
            cfg.continuousDragEnabled = true
            cfg.detentsEnabled = true
            cfg.overlapEnabled = true
            cfg.rotationSnapEnabled = false
        case .crispGlass:
            cfg.isEnabled = true
            cfg.globalIntensity = 0.78
            cfg.globalSharpness = 0.74
            cfg.tapEnabled = true
            cfg.continuousDragEnabled = true
            cfg.detentsEnabled = true
            cfg.overlapEnabled = true
            cfg.rotationSnapEnabled = true
        case .liquidHeavy:
            cfg.isEnabled = true
            cfg.globalIntensity = 1.0
            cfg.globalSharpness = 0.42
            cfg.tapEnabled = true
            cfg.continuousDragEnabled = true
            cfg.detentsEnabled = true
            cfg.overlapEnabled = true
            cfg.rotationSnapEnabled = true
        case .custom:
            break
        }
        return cfg
    }
}
