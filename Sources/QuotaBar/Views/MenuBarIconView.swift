import AppKit
import SwiftUI
import QuotaBarCore

/// Renders a crisp Retina template `NSImage` for the macOS menu bar:
/// a minimalist countdown ring with a clock hand that immediately communicates
/// quota reset / unlock timing and adapts automatically to Light/Dark menu bars.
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
            let lineWidth: CGFloat = 1.9

            ctx.setLineCap(.round)

            // Outer subtle track ring (template images must use NSColor.black with alpha)
            ctx.setStrokeColor(NSColor.black.withAlphaComponent(0.32).cgColor)
            ctx.setLineWidth(lineWidth)
            ctx.addArc(center: center, radius: radius, startAngle: 0, endAngle: .pi * 2, clockwise: false)
            ctx.strokePath()

            // Active progress arc (clockwise from 12 o'clock)
            let clamped = max(0.0, min(1.0, fillFraction))
            if clamped > 0.01 {
                let startAngle = CGFloat.pi / 2
                let endAngle = startAngle - CGFloat(clamped) * 2 * .pi
                ctx.setStrokeColor(NSColor.black.cgColor)
                ctx.setLineWidth(lineWidth)
                ctx.addArc(center: center, radius: radius, startAngle: startAngle, endAngle: endAngle, clockwise: true)
                ctx.strokePath()
            }

            // Minimalist clock hands at center
            ctx.setStrokeColor(NSColor.black.cgColor)
            ctx.setLineWidth(1.6)
            ctx.move(to: center)
            ctx.addLine(to: CGPoint(x: center.x, y: center.y + 3.6)) // 12 o'clock hand
            ctx.move(to: center)
            if isExhausted {
                // Hand pointing right (waiting / cooldown)
                ctx.addLine(to: CGPoint(x: center.x + 2.8, y: center.y))
            } else {
                // Hand pointing ~2 o'clock (active / ready)
                ctx.addLine(to: CGPoint(x: center.x + 2.4, y: center.y + 1.4))
            }
            ctx.strokePath()

            // Center pivot dot
            ctx.setFillColor(NSColor.black.cgColor)
            ctx.fillEllipse(in: CGRect(x: center.x - 1.15, y: center.y - 1.15, width: 2.3, height: 2.3))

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

/// Mini brand mark for the popover header matching the dark-teal luminous `tokens-menubar` aesthetic.
struct QuotaBarBrandIcon: View {
    var size: CGFloat = 24

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(red: 0.11, green: 0.19, blue: 0.20), Color(red: 0.04, green: 0.08, blue: 0.09)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
                .stroke(Color.white.opacity(0.08), lineWidth: 0.6)
                .padding(size * 0.12)

            Circle()
                .trim(from: 0.0, to: 0.72)
                .stroke(
                    LinearGradient(colors: [LG.emerald, LG.cyan], startPoint: .topLeading, endPoint: .bottomTrailing),
                    style: StrokeStyle(lineWidth: size * 0.09, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .padding(size * 0.24)
                .shadow(color: LG.emerald.opacity(0.45), radius: 2)

            Image(systemName: "clock")
                .font(.system(size: size * 0.26, weight: .bold))
                .foregroundStyle(Color.white.opacity(0.92))
        }
        .frame(width: size, height: size)
        .overlay(
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .stroke(Color.white.opacity(0.14), lineWidth: 0.6)
        )
    }
}
