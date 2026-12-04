import Foundation
import CoreGraphics

enum PresetScenes {
    static let all: [SandboxScene] = [
        navBarFidget,
        coloredMercurySwirl,
        stainedGlassPrismStack,
        refractionLab,
        morphingDock
    ]

    static var navBarFidget: SandboxScene {
        var nav = GlassElement.makeDefault(
            kind: .widget(.floatingNavBar),
            at: CGPoint(x: 0.5, y: 0.72),
            zIndex: 2,
            tint: .cyan
        )
        nav.glassVariant = .regular

        var orb1 = GlassElement.makeDefault(
            kind: .shape(.circle),
            at: CGPoint(x: 0.34, y: 0.40),
            zIndex: 0,
            tint: .electricBlue
        )
        orb1.scale = 1.15

        var orb2 = GlassElement.makeDefault(
            kind: .shape(.squircle),
            at: CGPoint(x: 0.65, y: 0.42),
            zIndex: 1,
            tint: .magenta
        )
        orb2.scale = 1.05

        var badge = GlassElement.makeDefault(
            kind: .badge(BadgeConfig(text: "Liquid Glass", symbolName: "sparkles", showsSymbol: true, showsText: true)),
            at: CGPoint(x: 0.5, y: 0.24),
            zIndex: 3,
            tint: .clearWhite
        )
        badge.tintOpacity = 0.15

        var pattern = PatternConfig()
        pattern.generator = .refractionGrid
        pattern.tileScale = 1.1
        pattern.pureBlackOLED = true
        pattern.palette = PatternPalettePreset.all[0].colors

        return SandboxScene(
            id: UUID(uuidString: "11111111-1111-1111-1111-111111111101") ?? UUID(),
            name: "Nav Bar Fidget",
            opticalMode: .native,
            nativeConfig: NativeGlassConfig(containerMergeSpacing: 46, backlitGelMixing: false, transitionMode: .matchedGeometry),
            elements: [orb1, orb2, nav, badge],
            backdropSource: .pattern,
            patternConfig: pattern
        )
    }

    static var coloredMercurySwirl: SandboxScene {
        var c1 = GlassElement.makeDefault(kind: .shape(.circle), at: CGPoint(x: 0.36, y: 0.43), zIndex: 0, tint: .ruby)
        c1.scale = 1.28
        c1.velocityX = 0.04; c1.velocityY = 0.025

        var c2 = GlassElement.makeDefault(kind: .shape(.circle), at: CGPoint(x: 0.62, y: 0.45), zIndex: 1, tint: .electricBlue)
        c2.scale = 1.24
        c2.velocityX = -0.035; c2.velocityY = 0.03

        var c3 = GlassElement.makeDefault(kind: .shape(.organicBlob), at: CGPoint(x: 0.48, y: 0.58), zIndex: 2, tint: .amber)
        c3.scale = 1.1
        c3.velocityX = 0.02; c3.velocityY = -0.04

        var c4 = GlassElement.makeDefault(kind: .shape(.capsule), at: CGPoint(x: 0.50, y: 0.31), zIndex: 3, tint: .cyan)
        c4.rotationDegrees = 18
        c4.velocityX = -0.025; c4.velocityY = 0.02

        var pattern = PatternConfig()
        pattern.generator = .meshGradient
        pattern.tileScale = 1.0
        pattern.pureBlackOLED = true
        pattern.palette = PatternPalettePreset.all[3].colors

        var mercury = MercuryGlassConfig()
        mercury.mergeRadius = 48.0
        mercury.colorSwirlSharpness = 0.09
        mercury.indexOfRefraction = 1.64
        mercury.chromaticDispersion = 0.42

        return SandboxScene(
            id: UUID(uuidString: "11111111-1111-1111-1111-111111111102") ?? UUID(),
            name: "Colored Mercury Swirl",
            opticalMode: .mercury,
            mercuryConfig: mercury,
            elements: [c1, c2, c3, c4],
            backdropSource: .pattern,
            patternConfig: pattern,
            playgroundMotionEnabled: true,
            playgroundMotionStyle: .orbitalSwirl
        )
    }

    static var stainedGlassPrismStack: SandboxScene {
        var bottom = GlassElement.makeDefault(kind: .shape(.polygon), at: CGPoint(x: 0.45, y: 0.52), zIndex: 0, tint: .electricBlue)
        bottom.shapeParams.polygonSides = 6
        bottom.scale = 1.65

        var mid = GlassElement.makeDefault(kind: .shape(.star), at: CGPoint(x: 0.54, y: 0.46), zIndex: 1, tint: .magenta)
        mid.shapeParams.starPoints = 6
        mid.shapeParams.starInnerRatio = 0.52
        mid.scale = 1.38
        mid.rotationDegrees = 15

        var top = GlassElement.makeDefault(kind: .shape(.ring), at: CGPoint(x: 0.49, y: 0.49), zIndex: 2, tint: .amber)
        top.shapeParams.ringThicknessRatio = 0.30
        top.scale = 1.15

        var loupe = GlassElement.makeDefault(kind: .widget(.magnifierLoupe), at: CGPoint(x: 0.64, y: 0.64), zIndex: 3, tint: .clearWhite)
        loupe.opticalDensityMultiplier = 0.15

        var pattern = PatternConfig()
        pattern.generator = .spirographMandala
        pattern.symmetryFold = 8
        pattern.pureBlackOLED = true
        pattern.palette = PatternPalettePreset.all[2].colors

        return SandboxScene(
            id: UUID(uuidString: "11111111-1111-1111-1111-111111111103") ?? UUID(),
            name: "Stained Glass Prism Stack",
            opticalMode: .stainedGlass,
            elements: [bottom, mid, top, loupe],
            backdropSource: .pattern,
            patternConfig: pattern
        )
    }

    static var refractionLab: SandboxScene {
        var loupe = GlassElement.makeDefault(kind: .widget(.magnifierLoupe), at: CGPoint(x: 0.38, y: 0.45), zIndex: 0, tint: .clearWhite)
        loupe.scale = 1.3
        loupe.opticalDensityMultiplier = 0.1

        var heart = GlassElement.makeDefault(kind: .shape(.heart), at: CGPoint(x: 0.65, y: 0.42), zIndex: 1, tint: .ruby)
        heart.scale = 1.15

        var scrubber = GlassElement.makeDefault(kind: .widget(.segmentedScrubber), at: CGPoint(x: 0.50, y: 0.68), zIndex: 2, tint: .cyan)

        var pattern = PatternConfig()
        pattern.generator = .refractionGrid
        pattern.tileScale = 1.4
        pattern.strokeWidth = 0.14
        pattern.pureBlackOLED = true
        pattern.palette = PatternPalettePreset.all[1].colors

        var mercury = MercuryGlassConfig()
        mercury.indexOfRefraction = 2.42 // Diamond preset
        mercury.chromaticDispersion = 0.72
        mercury.mergeRadius = 24.0

        return SandboxScene(
            id: UUID(uuidString: "11111111-1111-1111-1111-111111111104") ?? UUID(),
            name: "Refraction Lab",
            opticalMode: .mercury,
            mercuryConfig: mercury,
            elements: [loupe, heart, scrubber],
            backdropSource: .pattern,
            patternConfig: pattern
        )
    }

    static var morphingDock: SandboxScene {
        var fab = GlassElement.makeDefault(kind: .widget(.expandableFABCluster), at: CGPoint(x: 0.5, y: 0.48), zIndex: 2, tint: .violet)
        fab.widgetState.isExpanded = true
        fab.widgetState.expandProgress = 1.0

        var trio = GlassElement.makeDefault(kind: .widget(.buttonTrio), at: CGPoint(x: 0.5, y: 0.73), zIndex: 1, tint: .cyan)

        var orb = GlassElement.makeDefault(kind: .shape(.circle), at: CGPoint(x: 0.5, y: 0.27), zIndex: 0, tint: .emerald)
        orb.scale = 1.1

        var pattern = PatternConfig()
        pattern.generator = .hexHoneycomb
        pattern.pureBlackOLED = true
        pattern.palette = PatternPalettePreset.all[5].colors

        return SandboxScene(
            id: UUID(uuidString: "11111111-1111-1111-1111-111111111105") ?? UUID(),
            name: "Morphing Dock",
            opticalMode: .native,
            nativeConfig: NativeGlassConfig(containerMergeSpacing: 52, backlitGelMixing: true, transitionMode: .matchedGeometry),
            elements: [orb, trio, fab],
            backdropSource: .pattern,
            patternConfig: pattern
        )
    }
}
