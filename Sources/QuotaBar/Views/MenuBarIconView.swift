import AppKit
import SwiftUI
import QuotaBarCore

/// Renders a crisp Retina template `NSImage` for the macOS menu bar:
/// a monochrome silhouette matching QuotaBar's AppIcon (concentric quota arcs + center clock hands).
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
            let startAngle = CGFloat.pi / 2 // 12 o'clock

            ctx.setLineCap(.round)

            // Outer quota ring (r = 7.35, stroke = 1.75)
            let outerR: CGFloat = 7.35
            let outerW: CGFloat = 1.75
            ctx.setStrokeColor(NSColor.black.withAlphaComponent(0.24).cgColor)
            ctx.setLineWidth(outerW)
            ctx.addArc(center: center, radius: outerR, startAngle: 0, endAngle: .pi * 2, clockwise: false)
            ctx.strokePath()

            let clamped = max(0.0, min(1.0, fillFraction))
            let outerSweep = (clamped > 0.01 ? max(0.22, clamped * 0.78) : 0.0) * 2 * .pi
            if outerSweep > 0 {
                ctx.setStrokeColor(NSColor.black.cgColor)
                ctx.setLineWidth(outerW)
                ctx.addArc(center: center, radius: outerR, startAngle: startAngle, endAngle: startAngle - outerSweep, clockwise: true)
                ctx.strokePath()
            }

            // Inner quota ring (r = 4.9, stroke = 1.6)
            let innerR: CGFloat = 4.9
            let innerW: CGFloat = 1.6
            ctx.setStrokeColor(NSColor.black.withAlphaComponent(0.22).cgColor)
            ctx.setLineWidth(innerW)
            ctx.addArc(center: center, radius: innerR, startAngle: 0, endAngle: .pi * 2, clockwise: false)
            ctx.strokePath()

            if !isExhausted {
                let innerSweep: CGFloat = (isRefreshing ? 0.45 : 0.60) * 2 * .pi
                ctx.setStrokeColor(NSColor.black.cgColor)
                ctx.setLineWidth(innerW)
                ctx.addArc(center: center, radius: innerR, startAngle: startAngle, endAngle: startAngle - innerSweep, clockwise: true)
                ctx.strokePath()
            }

            // Crisp miniature clock hands in the center matching the AppIcon
            ctx.setStrokeColor(NSColor.black.withAlphaComponent(isExhausted ? 0.55 : 1.0).cgColor)
            ctx.setLineWidth(1.3)
            ctx.move(to: center)
            ctx.addLine(to: CGPoint(x: center.x, y: center.y + 2.4)) // 12 o'clock
            ctx.move(to: center)
            ctx.addLine(to: CGPoint(x: center.x + 1.9, y: center.y - 1.2)) // ~4 o'clock
            ctx.strokePath()

            ctx.setFillColor(NSColor.black.withAlphaComponent(isExhausted ? 0.55 : 1.0).cgColor)
            ctx.fillEllipse(in: CGRect(x: center.x - 0.85, y: center.y - 0.85, width: 1.7, height: 1.7))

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

/// Brand mark for the popover header: renders the exact bundled AppIcon.icns
/// (with a matching 3-ring + clock-hands vector fallback when running via `swift run`).
struct QuotaBarBrandIcon: View {
    var size: CGFloat = 26

    var body: some View {
        if let appIcon = NSImage(named: NSImage.applicationIconName),
           Bundle.main.bundlePath.hasSuffix(".app") {
            Image(nsImage: appIcon)
                .resizable()
                .interpolation(.high)
                .frame(width: size, height: size)
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(red: 0.09, green: 0.18, blue: 0.19), Color(red: 0.03, green: 0.06, blue: 0.07)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )

                // Outer cyan-mint ring
                Circle()
                    .trim(from: 0.0, to: 0.78)
                    .stroke(
                        LinearGradient(colors: [LG.emerald, LG.cyan], startPoint: .top, endPoint: .bottom),
                        style: StrokeStyle(lineWidth: size * 0.075, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .padding(size * 0.15)

                // Middle emerald ring
                Circle()
                    .trim(from: 0.0, to: 0.62)
                    .stroke(LG.emerald, style: StrokeStyle(lineWidth: size * 0.07, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .padding(size * 0.26)

                // Inner amber ring
                Circle()
                    .trim(from: 0.0, to: 0.44)
                    .stroke(LG.amber, style: StrokeStyle(lineWidth: size * 0.065, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .padding(size * 0.36)
            }
            .frame(width: size, height: size)
            .overlay(
                RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                    .stroke(Color.white.opacity(0.14), lineWidth: 0.6)
            )
        }
    }
}
