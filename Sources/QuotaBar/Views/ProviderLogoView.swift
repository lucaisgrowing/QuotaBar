import SwiftUI
import QuotaBarCore

/// Crisp vector brand marks for Antigravity, Claude, and OpenAI.
struct ProviderLogoView: View {
    let provider: ProviderKind
    var size: CGFloat = 12

    var body: some View {
        switch provider {
        case .antigravity:
            AntigravityGlyph()
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.26, green: 0.52, blue: 0.96), // Google Blue
                            Color(red: 0.20, green: 0.66, blue: 0.52), // Teal/Green
                            Color(red: 0.98, green: 0.74, blue: 0.02), // Amber
                            Color(red: 0.92, green: 0.26, blue: 0.21)  // Red
                        ],
                        startPoint: .bottomLeading,
                        endPoint: .topTrailing
                    )
                )
                .frame(width: size, height: size)

        case .claude:
            ClaudeStarburstGlyph()
                .fill(Color(red: 0.85, green: 0.47, blue: 0.34)) // Anthropic terracotta #D97757
                .frame(width: size, height: size)

        case .openai:
            OpenAIBlossomGlyph()
                .stroke(
                    Color(red: 0.20, green: 0.83, blue: 0.60), // OpenAI emerald/mint
                    style: StrokeStyle(lineWidth: max(1.0, size * 0.115), lineCap: .round, lineJoin: .round)
                )
                .frame(width: size, height: size)
        }
    }
}

/// Antigravity ascending curved A-arch glyph.
private struct AntigravityGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        var p = Path()

        // Outer ascending silhouette (rounded apex + flared feet)
        p.move(to: CGPoint(x: w * 0.14, y: h * 0.88))
        p.addCurve(
            to: CGPoint(x: w * 0.46, y: h * 0.12),
            control1: CGPoint(x: w * 0.24, y: h * 0.56),
            control2: CGPoint(x: w * 0.36, y: h * 0.24)
        )
        p.addQuadCurve(
            to: CGPoint(x: w * 0.54, y: h * 0.12),
            control: CGPoint(x: w * 0.50, y: h * 0.06)
        )
        p.addCurve(
            to: CGPoint(x: w * 0.86, y: h * 0.88),
            control1: CGPoint(x: w * 0.64, y: h * 0.24),
            control2: CGPoint(x: w * 0.76, y: h * 0.56)
        )
        p.addQuadCurve(
            to: CGPoint(x: w * 0.72, y: h * 0.88),
            control: CGPoint(x: w * 0.80, y: h * 0.94)
        )
        // Inner floating arch cutout
        p.addCurve(
            to: CGPoint(x: w * 0.50, y: h * 0.56),
            control1: CGPoint(x: w * 0.66, y: h * 0.70),
            control2: CGPoint(x: w * 0.59, y: h * 0.56)
        )
        p.addCurve(
            to: CGPoint(x: w * 0.28, y: h * 0.88),
            control1: CGPoint(x: w * 0.41, y: h * 0.56),
            control2: CGPoint(x: w * 0.34, y: h * 0.70)
        )
        p.addQuadCurve(
            to: CGPoint(x: w * 0.14, y: h * 0.88),
            control: CGPoint(x: w * 0.20, y: h * 0.94)
        )
        p.closeSubpath()
        return p
    }
}

/// Claude 10-ray organic starburst glyph.
private struct ClaudeStarburstGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        let cx = rect.midX
        let cy = rect.midY
        let outerR = min(rect.width, rect.height) * 0.48
        let innerR = outerR * 0.28
        let rays = 10
        var p = Path()

        for i in 0..<rays {
            let baseAngle = (Double(i) / Double(rays)) * 2.0 * .pi - .pi / 2.0
            let halfSpread = (.pi / Double(rays)) * 0.52
            let tipLength = (i % 2 == 0) ? outerR : outerR * 0.86

            let leftInner = CGPoint(
                x: cx + CGFloat(cos(baseAngle - halfSpread)) * innerR,
                y: cy + CGFloat(sin(baseAngle - halfSpread)) * innerR
            )
            let tip = CGPoint(
                x: cx + CGFloat(cos(baseAngle)) * tipLength,
                y: cy + CGFloat(sin(baseAngle)) * tipLength
            )
            let rightInner = CGPoint(
                x: cx + CGFloat(cos(baseAngle + halfSpread)) * innerR,
                y: cy + CGFloat(sin(baseAngle + halfSpread)) * innerR
            )

            if i == 0 {
                p.move(to: leftInner)
            } else {
                p.addLine(to: leftInner)
            }
            p.addLine(to: tip)
            p.addLine(to: rightInner)
        }
        p.closeSubpath()
        return p
    }
}

/// OpenAI 6-petal hexagonal blossom knot glyph.
private struct OpenAIBlossomGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        let cx = rect.midX
        let cy = rect.midY
        let r = min(rect.width, rect.height) * 0.42
        let petalR = r * 0.50
        let orbitR = r * 0.48
        var p = Path()

        for i in 0..<6 {
            let angle = (Double(i) / 6.0) * 2.0 * .pi - .pi / 2.0
            let px = cx + CGFloat(cos(angle)) * orbitR
            let py = cy + CGFloat(sin(angle)) * orbitR
            let startDeg = (angle * 180.0 / .pi) - 105.0
            let endDeg = startDeg + 215.0
            p.move(to: CGPoint(
                x: px + CGFloat(cos(startDeg * .pi / 180.0)) * petalR,
                y: py + CGFloat(sin(startDeg * .pi / 180.0)) * petalR
            ))
            p.addArc(
                center: CGPoint(x: px, y: py),
                radius: petalR,
                startAngle: .degrees(startDeg),
                endAngle: .degrees(endDeg),
                clockwise: false
            )
        }
        return p
    }
}
