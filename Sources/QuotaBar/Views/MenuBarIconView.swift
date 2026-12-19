import AppKit
import SwiftUI
import QuotaBarCore

/// Renders a crisp Retina template `NSImage` for the macOS menu bar:
/// a minimal concentric progress ring with a tiny center spark that automatically
/// adapts to Light/Dark menu bars via `isTemplate = true`.
enum MenuBarIconRenderer {
    static func renderTemplateIcon(
        fillFraction: Double,
        isRefreshing: Bool = false,
        isExhausted: Bool = false
    ) -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: false) { rect in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            let center = CGPoint(x: rect.midX, y: rect.midY)
            let radius: CGFloat = 6.75
            let lineWidth: CGFloat = 2.0

            ctx.setLineCap(.round)

            // Outer subtle track ring
            ctx.setStrokeColor(NSColor.labelColor.withAlphaComponent(0.28).cgColor)
            ctx.setLineWidth(lineWidth)
            ctx.addArc(center: center, radius: radius, startAngle: 0, endAngle: .pi * 2, clockwise: false)
            ctx.strokePath()

            // Active progress arc (clockwise from 12 o'clock)
            let clamped = max(0.0, min(1.0, fillFraction))
            if clamped > 0.01 {
                let startAngle = CGFloat.pi / 2
                let endAngle = startAngle - CGFloat(clamped) * 2 * .pi
                ctx.setStrokeColor(NSColor.labelColor.cgColor)
                ctx.setLineWidth(lineWidth)
                ctx.addArc(center: center, radius: radius, startAngle: startAngle, endAngle: endAngle, clockwise: true)
                ctx.strokePath()
            }

            // Center motif: subtle four-point star when available, tiny pause/exclamation dot when exhausted
            ctx.setFillColor(NSColor.labelColor.cgColor)
            if isExhausted {
                // Small horizontal dash indicating waiting/cooldown
                let dashRect = CGRect(x: center.x - 2.4, y: center.y - 0.85, width: 4.8, height: 1.7)
                let path = CGPath(roundedRect: dashRect, cornerWidth: 0.85, cornerHeight: 0.85, transform: nil)
                ctx.addPath(path)
                ctx.fillPath()
            } else {
                // Minimal 4-point AI spark at center
                let rOuter: CGFloat = isRefreshing ? 2.6 : 3.0
                let rInner: CGFloat = 1.0
                let star = CGMutablePath()
                for i in 0..<8 {
                    let angle = CGFloat(i) * (.pi / 4) - (.pi / 2)
                    let r = (i % 2 == 0) ? rOuter : rInner
                    let pt = CGPoint(x: center.x + cos(angle) * r, y: center.y + sin(angle) * r)
                    if i == 0 {
                        star.move(to: pt)
                    } else {
                        star.addLine(to: pt)
                    }
                }
                star.closeSubpath()
                ctx.addPath(star)
                ctx.fillPath()
            }

            return true
        }
        image.isTemplate = true
        return image
    }
}

/// Polished gradient squircle badge for providers inside the popover UI.
struct ProviderBadgeIcon: View {
    let provider: ProviderKind
    var size: CGFloat = 26

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .fill(gradient)
            Image(systemName: provider.symbolName)
                .font(.system(size: size * 0.46, weight: .semibold))
                .foregroundStyle(.white)
        }
        .frame(width: size, height: size)
        .shadow(color: shadowColor.opacity(0.25), radius: 3, y: 1)
    }

    private var gradient: LinearGradient {
        switch provider {
        case .antigravity:
            return LinearGradient(
                colors: [Color(red: 0.14, green: 0.56, blue: 1.0), Color(red: 0.36, green: 0.32, blue: 0.96)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .claude:
            return LinearGradient(
                colors: [Color(red: 0.96, green: 0.54, blue: 0.24), Color(red: 0.84, green: 0.34, blue: 0.18)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .openai:
            return LinearGradient(
                colors: [Color(red: 0.10, green: 0.74, blue: 0.58), Color(red: 0.06, green: 0.52, blue: 0.48)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }

    private var shadowColor: Color {
        switch provider {
        case .antigravity: return .blue
        case .claude: return .orange
        case .openai: return .teal
        }
    }
}

/// Mini brand mark for the popover header matching the stacked glass QuotaBar AppIcon.
struct QuotaBarBrandIcon: View {
    var size: CGFloat = 22

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(red: 0.12, green: 0.15, blue: 0.21), Color(red: 0.07, green: 0.09, blue: 0.14)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            VStack(spacing: size * 0.11) {
                miniBar(fill: 0.84, colors: [.cyan, .blue])
                miniBar(fill: 0.56, colors: [.orange, .yellow])
                miniBar(fill: 0.34, colors: [.mint, .teal])
            }
            .padding(.horizontal, size * 0.18)
        }
        .frame(width: size, height: size)
        .overlay(
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .stroke(.white.opacity(0.16), lineWidth: 0.5)
        )
    }

    private func miniBar(fill: CGFloat, colors: [Color]) -> some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(.white.opacity(0.14))
                Capsule()
                    .fill(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(3, geo.size.width * fill))
            }
        }
        .frame(height: size * 0.15)
    }
}
