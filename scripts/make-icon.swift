#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

// Renders a mathematically perfect 1024x1024 macOS squircle AppIcon for QuotaBar:
// Deep obsidian-teal gradient + subtle inner hairline + 3 thick, continuous concentric
// quota rings (cyan-mint, emerald-teal, warm amber-gold) + crisp white clock hands.

let size: CGFloat = 1024
let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: Int(size),
    pixelsHigh: Int(size),
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
)!

NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let ctx = NSGraphicsContext.current!.cgContext
let colorSpace = CGColorSpaceCreateDeviceRGB()

// Standard macOS icon inset: 824x824 centered on 1024x1024 transparent canvas
let insetRect = CGRect(x: 100, y: 100, width: 824, height: 824)
let cornerRadius: CGFloat = 185.4
let squirclePath = CGPath(roundedRect: insetRect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)

// 1. Soft macOS drop shadow
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 28, color: NSColor.black.withAlphaComponent(0.38).cgColor)
ctx.addPath(squirclePath)
ctx.setFillColor(NSColor(srgbRed: 0.04, green: 0.08, blue: 0.09, alpha: 1).cgColor)
ctx.fillPath()
ctx.restoreGState()

// 2. Clip to squircle & fill deep obsidian-teal vertical/diagonal gradient
ctx.saveGState()
ctx.addPath(squirclePath)
ctx.clip()

let bgColors = [
    NSColor(srgbRed: 24/255, green: 46/255, blue: 49/255, alpha: 1).cgColor,  // #182E31 top-left
    NSColor(srgbRed: 14/255, green: 27/255, blue: 30/255, alpha: 1).cgColor,  // #0E1B1E mid
    NSColor(srgbRed: 6/255,  green: 13/255, blue: 15/255, alpha: 1).cgColor   // #060D0F bottom-right
] as CFArray
let bgGrad = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 0.5, 1.0])!
ctx.drawLinearGradient(
    bgGrad,
    start: CGPoint(x: insetRect.minX, y: insetRect.maxY),
    end: CGPoint(x: insetRect.maxX, y: insetRect.minY),
    options: []
)

// Subtle radial lift at center-top
let center = CGPoint(x: size / 2, y: size / 2)
let liftGrad = CGGradient(
    colorsSpace: colorSpace,
    colors: [
        NSColor(srgbRed: 0.16, green: 0.42, blue: 0.42, alpha: 0.22).cgColor,
        NSColor.clear.cgColor
    ] as CFArray,
    locations: [0.0, 1.0]
)!
ctx.drawRadialGradient(liftGrad, startCenter: center, startRadius: 20, endCenter: center, endRadius: 420, options: [])

// 3. Subtle inner rounded hairline frame (tokens-menubar signature)
let innerInset = insetRect.insetBy(dx: 38, dy: 38)
let innerPath = CGPath(roundedRect: innerInset, cornerWidth: 152, cornerHeight: 152, transform: nil)
ctx.addPath(innerPath)
ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.11).cgColor)
ctx.setLineWidth(3.0)
ctx.strokePath()

// Helper to draw a smooth gradient ring arc clockwise from 12 o'clock
func drawRing(
    radius: CGFloat,
    lineWidth: CGFloat,
    fraction: CGFloat,
    trackColor: NSColor,
    startColor: NSColor,
    endColor: NSColor,
    glowColor: NSColor
) {
    // Track ring
    ctx.saveGState()
    ctx.setStrokeColor(trackColor.cgColor)
    ctx.setLineWidth(lineWidth)
    ctx.addArc(center: center, radius: radius, startAngle: 0, endAngle: .pi * 2, clockwise: false)
    ctx.strokePath()
    ctx.restoreGState()

    // Active continuous arc (drawn as smoothly interpolated dense segments for true angular gradient)
    let startAngle = CGFloat.pi / 2 // 12 o'clock
    let totalSweep = fraction * 2 * .pi
    let steps = 180

    // Soft outer luminescence pass
    ctx.saveGState()
    ctx.setShadow(offset: .zero, blur: 22, color: glowColor.withAlphaComponent(0.42).cgColor)
    ctx.setLineCap(.round)
    ctx.setLineWidth(lineWidth)
    ctx.setStrokeColor(startColor.cgColor)
    ctx.addArc(center: center, radius: radius, startAngle: startAngle, endAngle: startAngle - totalSweep, clockwise: true)
    ctx.strokePath()
    ctx.restoreGState()

    // Smooth angular gradient pass
    let sRGB = startColor.usingColorSpace(.sRGB)!
    let eRGB = endColor.usingColorSpace(.sRGB)!

    ctx.saveGState()
    ctx.setLineWidth(lineWidth)
    ctx.setLineCap(.round)

    for i in 0..<steps {
        let t0 = CGFloat(i) / CGFloat(steps)
        let t1 = CGFloat(i + 1) / CGFloat(steps)
        let tMid = (t0 + t1) * 0.5

        let r = sRGB.redComponent + (eRGB.redComponent - sRGB.redComponent) * tMid
        let g = sRGB.greenComponent + (eRGB.greenComponent - sRGB.greenComponent) * tMid
        let b = sRGB.blueComponent + (eRGB.blueComponent - sRGB.blueComponent) * tMid

        let a0 = startAngle - t0 * totalSweep
        let a1 = startAngle - t1 * totalSweep

        ctx.setStrokeColor(NSColor(srgbRed: r, green: g, blue: b, alpha: 1.0).cgColor)
        ctx.addArc(center: center, radius: radius, startAngle: a0, endAngle: a1, clockwise: true)
        ctx.strokePath()
    }
    ctx.restoreGState()
}

// 4. Three thick, tightly-nested, unbroken concentric quota rings
let ringWidth: CGFloat = 52
let ringGap: CGFloat = 18

// Outer ring (~78%): luminous cyan -> bright mint (5h quota)
drawRing(
    radius: 274,
    lineWidth: ringWidth,
    fraction: 0.78,
    trackColor: NSColor(srgbRed: 0.14, green: 0.34, blue: 0.38, alpha: 0.28),
    startColor: NSColor(srgbRed: 0.28, green: 0.96, blue: 0.76, alpha: 1),
    endColor: NSColor(srgbRed: 0.14, green: 0.76, blue: 0.98, alpha: 1),
    glowColor: NSColor(srgbRed: 0.20, green: 0.88, blue: 0.88, alpha: 1)
)

// Middle ring (~62%): vibrant mint -> rich emerald-teal (weekly quota)
drawRing(
    radius: 274 - ringWidth - ringGap,
    lineWidth: ringWidth,
    fraction: 0.62,
    trackColor: NSColor(srgbRed: 0.10, green: 0.32, blue: 0.28, alpha: 0.28),
    startColor: NSColor(srgbRed: 0.24, green: 0.90, blue: 0.64, alpha: 1),
    endColor: NSColor(srgbRed: 0.08, green: 0.66, blue: 0.54, alpha: 1),
    glowColor: NSColor(srgbRed: 0.20, green: 0.84, blue: 0.62, alpha: 1)
)

// Inner ring (~44%): warm amber -> golden coral (multi-account / cooldown)
drawRing(
    radius: 274 - (ringWidth + ringGap) * 2,
    lineWidth: ringWidth,
    fraction: 0.44,
    trackColor: NSColor(srgbRed: 0.36, green: 0.24, blue: 0.10, alpha: 0.30),
    startColor: NSColor(srgbRed: 0.99, green: 0.78, blue: 0.30, alpha: 1),
    endColor: NSColor(srgbRed: 0.95, green: 0.50, blue: 0.20, alpha: 1),
    glowColor: NSColor(srgbRed: 0.98, green: 0.66, blue: 0.24, alpha: 1)
)

// 5. Crisp bold pure-white clock hands at center
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -3), blur: 10, color: NSColor.black.withAlphaComponent(0.35).cgColor)
ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.97).cgColor)
ctx.setLineCap(.round)
ctx.setLineWidth(20)

// 12 o'clock vertical hand
ctx.move(to: center)
ctx.addLine(to: CGPoint(x: center.x, y: center.y + 72))
ctx.strokePath()

// ~4 o'clock angled hand
let handAngle: CGFloat = -35 * .pi / 180
ctx.move(to: center)
ctx.addLine(to: CGPoint(x: center.x + cos(handAngle) * 66, y: center.y + sin(handAngle) * 66))
ctx.strokePath()

// Clean center pivot dot
ctx.setFillColor(NSColor.white.cgColor)
ctx.fillEllipse(in: CGRect(x: center.x - 16, y: center.y - 16, width: 32, height: 32))
ctx.restoreGState()

// Subtle top highlight rim on squircle
ctx.addPath(squirclePath)
ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.14).cgColor)
ctx.setLineWidth(3.5)
ctx.strokePath()

ctx.restoreGState()
NSGraphicsContext.restoreGraphicsState()

let dstURL = URL(fileURLWithPath: "Assets/AppIcon.png")
try FileManager.default.createDirectory(at: dstURL.deletingLastPathComponent(), withIntermediateDirectories: true)
guard let pngData = rep.representation(using: .png, properties: [:]) else {
    fputs("Failed to encode PNG\n", stderr)
    exit(1)
}
try pngData.write(to: dstURL)
print("Rendered \(dstURL.path)")
