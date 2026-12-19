import AppKit
import SwiftUI
import QuotaBarCore

/// Liquid Glass design tokens & components inspired by `tokens-menubar`:
/// - Behind-window dark `hudWindow` blur + dark feathered scrim + subtle micro-aurora glow
/// - Single-layer dark inset reading cards (No Glass-on-Glass)
/// - Luminous pastel accents on dark surfaces
enum LG {
    // Luminous Pastel Accents
    static let blue = Color(red: 0.36, green: 0.58, blue: 0.98)       // #5C94FA
    static let emerald = Color(red: 0.30, green: 0.86, blue: 0.56)    // #4CDB90
    static let amber = Color(red: 0.98, green: 0.75, blue: 0.32)      // #FABE52
    static let coral = Color(red: 1.00, green: 0.48, blue: 0.46)      // #FF7A75
    static let cyan = Color(red: 0.32, green: 0.82, blue: 0.92)       // #52D1EB
    static let teal = Color(red: 0.26, green: 0.50, blue: 0.51)       // tokensbar teal accent

    // Dark Ink
    static let inkPrimary = Color.white.opacity(0.95)
    static let inkSecondary = Color.white.opacity(0.68)
    static let inkTertiary = Color.white.opacity(0.46)

    // Surfaces
    static let scrimTop = Color(red: 0.045, green: 0.060, blue: 0.075)
    static let scrimBottom = Color(red: 0.060, green: 0.075, blue: 0.095)
    static let insetCardFill = Color.black.opacity(0.30)
    static let segmentTrackFill = Color.black.opacity(0.36)
    static let statusPillFill = Color.black.opacity(0.34)
    static let cardStroke = Color.white.opacity(0.08)
    static let hairline = Color.white.opacity(0.07)

    // Radii
    static let radiusSM: CGFloat = 10
    static let radiusMD: CGFloat = 12
    static let radiusLG: CGFloat = 14
    static let radiusShell: CGFloat = 18

    static func topLitStroke() -> LinearGradient {
        LinearGradient(
            colors: [Color.white.opacity(0.24), Color.white.opacity(0.08), Color.white.opacity(0.04)],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    static func providerColor(_ provider: ProviderKind) -> Color {
        switch provider {
        case .antigravity: return blue
        case .claude: return amber
        case .openai: return emerald
        }
    }
}

enum LGAuroraMode {
    case activeEmerald
    case warningAmber

    var stops: (Color, Color, Color) {
        switch self {
        case .activeEmerald:
            return (
                Color(red: 0.02, green: 0.59, blue: 0.41),
                Color(red: 0.20, green: 0.83, blue: 0.60),
                Color(red: 0.01, green: 0.52, blue: 0.78)
            )
        case .warningAmber:
            return (
                Color(red: 0.76, green: 0.25, blue: 0.05),
                Color(red: 0.98, green: 0.57, blue: 0.24),
                Color(red: 0.75, green: 0.09, blue: 0.36)
            )
        }
    }

    var radialAccent: Color {
        switch self {
        case .activeEmerald: return LG.emerald
        case .warningAmber: return LG.amber
        }
    }
}

struct LGWindowBlurBackdrop: NSViewRepresentable {
    var cornerRadius: CGFloat = LG.radiusShell

    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .hudWindow
        v.blendingMode = .behindWindow
        v.state = .active
        v.appearance = NSAppearance(named: .darkAqua)
        v.wantsLayer = true
        v.layer?.cornerRadius = cornerRadius
        v.layer?.cornerCurve = .continuous
        v.layer?.masksToBounds = true
        return v
    }

    func updateNSView(_ v: NSVisualEffectView, context: Context) {
        v.layer?.cornerRadius = cornerRadius
    }
}

struct LiquidGlassShell<Content: View>: View {
    let aurora: LGAuroraMode
    let cornerRadius: CGFloat
    @ViewBuilder let content: () -> Content

    init(
        aurora: LGAuroraMode = .activeEmerald,
        cornerRadius: CGFloat = LG.radiusShell,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.aurora = aurora
        self.cornerRadius = cornerRadius
        self.content = content
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let (s0, s1, s2) = aurora.stops

        content()
            .background {
                ZStack {
                    LGWindowBlurBackdrop(cornerRadius: cornerRadius)

                    LinearGradient(
                        colors: [LG.scrimTop.opacity(0.68), LG.scrimBottom.opacity(0.84)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .allowsHitTesting(false)

                    // Low-frequency micro-aurora refraction layer
                    ZStack {
                        RadialGradient(
                            colors: [aurora.radialAccent.opacity(0.16), .clear],
                            center: .top, startRadius: 10, endRadius: 260
                        )
                        RadialGradient(
                            colors: [s0.opacity(0.18), .clear],
                            center: UnitPoint(x: 0.14, y: 0.10), startRadius: 8, endRadius: 200
                        )
                        RadialGradient(
                            colors: [s1.opacity(0.14), .clear],
                            center: UnitPoint(x: 0.88, y: 0.16), startRadius: 6, endRadius: 190
                        )
                        RadialGradient(
                            colors: [s2.opacity(0.10), .clear],
                            center: UnitPoint(x: 0.78, y: 0.90), startRadius: 10, endRadius: 210
                        )
                    }
                    .allowsHitTesting(false)
                }
                .clipShape(shape)
            }
            .clipShape(shape)
            .overlay(
                shape.strokeBorder(LG.topLitStroke(), lineWidth: 0.75)
                    .allowsHitTesting(false)
            )
            .environment(\.colorScheme, .dark)
    }
}

struct LGInsetCard<Content: View>: View {
    var cornerRadius: CGFloat = LG.radiusLG
    @ViewBuilder let content: () -> Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content()
            .padding(11)
            .background(shape.fill(LG.insetCardFill))
            .overlay(shape.strokeBorder(LG.cardStroke, lineWidth: 0.75))
    }
}
