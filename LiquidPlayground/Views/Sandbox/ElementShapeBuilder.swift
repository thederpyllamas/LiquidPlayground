import SwiftUI

/// Matches every Metal analytic/JFA SDF shape so Native Liquid Glass mode mirrors Metal modes seamlessly.
enum ElementShapeBuilder {
    static func shape(for element: GlassElement, customShapes: [CustomDrawnShape]) -> AnyShape {
        switch element.kind {
        case .shape(let kind):
            switch kind {
            case .circle:
                return AnyShape(Circle())
            case .capsule:
                return AnyShape(Capsule())
            case .roundedRect:
                let minHalf = min(element.effectiveSize.width, element.effectiveSize.height) * 0.5
                return AnyShape(RoundedRectangle(cornerRadius: minHalf * element.shapeParams.cornerRadiusRatio, style: .circular))
            case .squircle:
                let minHalf = min(element.effectiveSize.width, element.effectiveSize.height) * 0.5
                return AnyShape(RoundedRectangle(cornerRadius: minHalf * 0.52, style: .continuous))
            case .polygon:
                return AnyShape(RegularPolygonShape(sides: element.shapeParams.polygonSides))
            case .star:
                return AnyShape(StarShape(points: element.shapeParams.starPoints, innerRatio: element.shapeParams.starInnerRatio))
            case .ring:
                return AnyShape(RingShape(thicknessRatio: element.shapeParams.ringThicknessRatio))
            case .heart:
                return AnyShape(HeartShape())
            case .organicBlob:
                return AnyShape(OrganicBlobShape(lobes: element.shapeParams.blobLobes, waviness: element.shapeParams.blobWaviness))
            case .customDrawn:
                if let cid = element.shapeParams.customShapeID,
                   let custom = customShapes.first(where: { $0.id == cid }) {
                    return AnyShape(CustomPolygonShape(normalizedPoints: custom.normalizedPoints))
                }
                return AnyShape(Circle())
            }
        case .badge:
            return AnyShape(Capsule())
        case .widget(let widget):
            switch widget {
            case .floatingNavBar, .segmentedScrubber, .buttonTrio:
                return AnyShape(Capsule())
            case .expandableFABCluster, .magnifierLoupe:
                return AnyShape(Circle())
            }
        }
    }
}

struct RegularPolygonShape: Shape {
    var sides: Int

    func path(in rect: CGRect) -> Path {
        let n = max(3, min(12, sides))
        let r = min(rect.width, rect.height) * 0.5
        let center = CGPoint(x: rect.midX, y: rect.midY)
        var path = Path()
        for i in 0..<n {
            let angle = (Double(i) / Double(n)) * 2.0 * .pi - .pi * 0.5
            let pt = CGPoint(x: center.x + cos(angle) * r, y: center.y + sin(angle) * r)
            if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
        }
        path.closeSubpath()
        return path
    }
}

struct StarShape: Shape {
    var points: Int
    var innerRatio: Double

    func path(in rect: CGRect) -> Path {
        let n = max(3, min(16, points))
        let outerR = min(rect.width, rect.height) * 0.5
        let innerR = outerR * min(max(innerRatio, 0.18), 0.9)
        let center = CGPoint(x: rect.midX, y: rect.midY)
        var path = Path()
        for i in 0..<(n * 2) {
            let r = (i % 2 == 0) ? outerR : innerR
            let angle = (Double(i) / Double(n * 2)) * 2.0 * .pi - .pi * 0.5
            let pt = CGPoint(x: center.x + cos(angle) * r, y: center.y + sin(angle) * r)
            if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
        }
        path.closeSubpath()
        return path
    }
}

struct RingShape: Shape {
    var thicknessRatio: Double

    func path(in rect: CGRect) -> Path {
        let outerR = min(rect.width, rect.height) * 0.5
        let innerR = outerR * (1.0 - min(max(thicknessRatio, 0.12), 0.72))
        let center = CGPoint(x: rect.midX, y: rect.midY)
        var path = Path()
        // Outer circle (clockwise) + inner circle (counter-clockwise) for non-zero winding cutout
        path.addArc(center: center, radius: outerR, startAngle: .zero, endAngle: .degrees(360), clockwise: false)
        path.closeSubpath()
        path.move(to: CGPoint(x: center.x + innerR, y: center.y))
        path.addArc(center: center, radius: innerR, startAngle: .zero, endAngle: .degrees(-360), clockwise: true)
        path.closeSubpath()
        return path
    }
}

struct HeartShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY + h * 0.90))
        path.addCurve(
            to: CGPoint(x: rect.minX + w * 0.06, y: rect.minY + h * 0.34),
            control1: CGPoint(x: rect.minX + w * 0.14, y: rect.minY + h * 0.68),
            control2: CGPoint(x: rect.minX + w * 0.06, y: rect.minY + h * 0.52)
        )
        path.addArc(
            center: CGPoint(x: rect.minX + w * 0.28, y: rect.minY + h * 0.30),
            radius: w * 0.22,
            startAngle: .degrees(180),
            endAngle: .degrees(0),
            clockwise: false
        )
        path.addArc(
            center: CGPoint(x: rect.minX + w * 0.72, y: rect.minY + h * 0.30),
            radius: w * 0.22,
            startAngle: .degrees(180),
            endAngle: .degrees(0),
            clockwise: false
        )
        path.addCurve(
            to: CGPoint(x: rect.midX, y: rect.minY + h * 0.90),
            control1: CGPoint(x: rect.minX + w * 0.94, y: rect.minY + h * 0.52),
            control2: CGPoint(x: rect.minX + w * 0.86, y: rect.minY + h * 0.68)
        )
        path.closeSubpath()
        return path
    }
}

struct OrganicBlobShape: Shape {
    var lobes: Int
    var waviness: Double

    func path(in rect: CGRect) -> Path {
        let steps = 72
        let r = min(rect.width, rect.height) * 0.5
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let k = Double(max(3, min(9, lobes)))
        let w = min(max(waviness, 0.04), 0.38)
        var path = Path()
        for i in 0...steps {
            let a = (Double(i) / Double(steps)) * 2.0 * .pi
            let wave = sin(k * a) * 0.65 + cos((k - 1.0) * a) * 0.35
            let rad = r * (0.86 + w * 0.45 * wave)
            let pt = CGPoint(x: center.x + cos(a) * rad, y: center.y + sin(a) * rad)
            if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
        }
        path.closeSubpath()
        return path
    }
}

struct CustomPolygonShape: Shape {
    var normalizedPoints: [CGPoint]

    func path(in rect: CGRect) -> Path {
        guard normalizedPoints.count >= 3 else { return Circle().path(in: rect) }
        var path = Path()
        for (idx, pt) in normalizedPoints.enumerated() {
            let mapped = CGPoint(
                x: rect.midX + pt.x * rect.width,
                y: rect.midY + pt.y * rect.height
            )
            if idx == 0 { path.move(to: mapped) } else { path.addLine(to: mapped) }
        }
        path.closeSubpath()
        return path
    }
}
