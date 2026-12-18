#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

/// Generates Daozai for macOS's custom Apple HIG squircle icon (`assets/AppIcon-1024.png` and `assets/AppIcon.icns`).
func drawFourPointStar(in ctx: CGContext, center: CGPoint, outerRadius: CGFloat, innerRatio: CGFloat = 0.24) {
    let r = outerRadius
    let c = r * innerRatio
    let path = CGMutablePath()
    path.move(to: CGPoint(x: center.x, y: center.y + r))
    path.addQuadCurve(to: CGPoint(x: center.x + r, y: center.y), control: CGPoint(x: center.x + c, y: center.y + c))
    path.addQuadCurve(to: CGPoint(x: center.x, y: center.y - r), control: CGPoint(x: center.x + c, y: center.y - c))
    path.addQuadCurve(to: CGPoint(x: center.x - r, y: center.y), control: CGPoint(x: center.x - c, y: center.y - c))
    path.addQuadCurve(to: CGPoint(x: center.x, y: center.y + r), control: CGPoint(x: center.x - c, y: center.y + c))
    path.closeSubpath()
    ctx.addPath(path)
    ctx.fillPath()
}

func renderIcon(size: Int) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: size,
        pixelsHigh: size,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
    rep.size = NSSize(width: size, height: size)

    NSGraphicsContext.saveGraphicsState()
    let nsCtx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = nsCtx
    let ctx = nsCtx.cgContext
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)
    ctx.interpolationQuality = .high

    // Normalize drawing coordinates to a 1024x1024 macOS icon grid (origin bottom-left)
    let scale = CGFloat(size) / 1024.0
    ctx.scaleBy(x: scale, y: scale)

    let cs = CGColorSpaceCreateDeviceRGB()

    // 1. Apple HIG macOS squircle bounds (824x824 centered inside 1024x1024)
    let tileRect = CGRect(x: 100, y: 100, width: 824, height: 824)
    let squirclePath = NSBezierPath(roundedRect: tileRect, xRadius: 185, yRadius: 185).cgPath

    // Soft ambient macOS Dock shadow
    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -16),
        blur: 32,
        color: CGColor(colorSpace: cs, components: [0.06, 0.08, 0.24, 0.34])!
    )
    ctx.addPath(squirclePath)
    ctx.setFillColor(CGColor(colorSpace: cs, components: [0.42, 0.49, 0.96, 1.0])!)
    ctx.fillPath()
    ctx.restoreGState()

    // 2. Clipped Glassy Periwinkle-Indigo-Aurora Background
    ctx.saveGState()
    ctx.addPath(squirclePath)
    ctx.clip()

    // Base rich gradient (signature Daozai periwinkle elevated with macOS depth)
    let bgColors = [
        CGColor(colorSpace: cs, components: [0.56, 0.67, 1.00, 1.0])!, // Luminous periwinkle top-left
        CGColor(colorSpace: cs, components: [0.43, 0.50, 0.97, 1.0])!, // Vibrant royal periwinkle center
        CGColor(colorSpace: cs, components: [0.30, 0.34, 0.87, 1.0])!  // Deep indigo bottom-right
    ] as CFArray
    if let bgGrad = CGGradient(colorsSpace: cs, colors: bgColors, locations: [0.0, 0.52, 1.0]) {
        ctx.drawLinearGradient(
            bgGrad,
            start: CGPoint(x: 120, y: 924),
            end: CGPoint(x: 900, y: 100),
            options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
        )
    }

    // Soft sky-cyan aurora bloom on bottom-left
    let cyanBloom = [
        CGColor(colorSpace: cs, components: [0.40, 0.86, 1.00, 0.36])!,
        CGColor(colorSpace: cs, components: [0.40, 0.86, 1.00, 0.0])!
    ] as CFArray
    if let bloomGrad = CGGradient(colorsSpace: cs, colors: cyanBloom, locations: [0.0, 1.0]) {
        ctx.drawRadialGradient(
            bloomGrad,
            startCenter: CGPoint(x: 240, y: 200),
            startRadius: 0,
            endCenter: CGPoint(x: 240, y: 200),
            endRadius: 430,
            options: [.drawsBeforeStartLocation]
        )
    }

    // Soft lavender-pink top-right highlight bloom
    let topBloom = [
        CGColor(colorSpace: cs, components: [0.85, 0.82, 1.00, 0.34])!,
        CGColor(colorSpace: cs, components: [0.85, 0.82, 1.00, 0.0])!
    ] as CFArray
    if let topGrad = CGGradient(colorsSpace: cs, colors: topBloom, locations: [0.0, 1.0]) {
        ctx.drawRadialGradient(
            topGrad,
            startCenter: CGPoint(x: 800, y: 840),
            startRadius: 0,
            endCenter: CGPoint(x: 800, y: 840),
            endRadius: 380,
            options: [.drawsBeforeStartLocation]
        )
    }

    // Top specular glass sheen
    let sheenColors = [
        CGColor(colorSpace: cs, components: [1.0, 1.0, 1.0, 0.24])!,
        CGColor(colorSpace: cs, components: [1.0, 1.0, 1.0, 0.0])!
    ] as CFArray
    if let sheen = CGGradient(colorsSpace: cs, colors: sheenColors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(
            sheen,
            start: CGPoint(x: 512, y: 924),
            end: CGPoint(x: 512, y: 610),
            options: []
        )
    }

    // 3. Sculpted Floating Obsidian Dynamic Island (gently tilted +10.5 deg)
    ctx.saveGState()
    ctx.translateBy(x: 492, y: 472)
    ctx.rotate(by: 11.5 * .pi / 180.0)

    let pillW: CGFloat = 604
    let pillH: CGFloat = 312
    let pillRect = CGRect(x: -pillW / 2, y: -pillH / 2, width: pillW, height: pillH)
    let pillPath = CGPath(roundedRect: pillRect, cornerWidth: pillH / 2, cornerHeight: pillH / 2, transform: nil)

    // Cast shadow onto the periwinkle tile
    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 4, height: -26),
        blur: 42,
        color: CGColor(colorSpace: cs, components: [0.08, 0.09, 0.30, 0.48])!
    )
    ctx.addPath(pillPath)
    ctx.setFillColor(CGColor(colorSpace: cs, components: [0.07, 0.08, 0.11, 1.0])!)
    ctx.fillPath()
    ctx.restoreGState()

    // Pill 3D obsidian surface gradient
    ctx.saveGState()
    ctx.addPath(pillPath)
    ctx.clip()
    let pillColors = [
        CGColor(colorSpace: cs, components: [0.16, 0.17, 0.22, 1.0])!,
        CGColor(colorSpace: cs, components: [0.08, 0.085, 0.11, 1.0])!,
        CGColor(colorSpace: cs, components: [0.04, 0.045, 0.06, 1.0])!
    ] as CFArray
    if let pillGrad = CGGradient(colorsSpace: cs, colors: pillColors, locations: [0.0, 0.45, 1.0]) {
        ctx.drawLinearGradient(
            pillGrad,
            start: CGPoint(x: 0, y: pillH / 2),
            end: CGPoint(x: 0, y: -pillH / 2),
            options: []
        )
    }
    ctx.restoreGState()

    // Crisp glass edge rim on the obsidian island
    ctx.saveGState()
    ctx.addPath(pillPath)
    ctx.setLineWidth(3.5)
    ctx.setStrokeColor(CGColor(colorSpace: cs, components: [1.0, 1.0, 1.0, 0.16])!)
    ctx.strokePath()
    ctx.restoreGState()

    // 4. Expressive Bright Daozai Capsule Eyes (with soft OLED glow)
    let eyeW: CGFloat = 68
    let eyeH: CGFloat = 146
    let eyeSpacing: CGFloat = 94

    ctx.saveGState()
    ctx.setShadow(
        offset: .zero,
        blur: 18,
        color: CGColor(colorSpace: cs, components: [0.78, 0.90, 1.0, 0.45])!
    )
    ctx.setFillColor(CGColor(colorSpace: cs, components: [0.99, 0.995, 1.0, 1.0])!)
    for dx in [-eyeSpacing, eyeSpacing] {
        let eyeRect = CGRect(x: dx - eyeW / 2, y: -eyeH / 2, width: eyeW, height: eyeH)
        let eyePath = CGPath(roundedRect: eyeRect, cornerWidth: eyeW / 2, cornerHeight: eyeW / 2, transform: nil)
        ctx.addPath(eyePath)
        ctx.fillPath()
    }
    ctx.restoreGState()
    ctx.restoreGState() // end island transform

    // 5. Luminous 4-Point Sparkle Star (top-right) + tiny accent star
    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -4),
        blur: 18,
        color: CGColor(colorSpace: cs, components: [1.0, 1.0, 1.0, 0.55])!
    )
    ctx.setFillColor(CGColor(colorSpace: cs, components: [1.0, 0.996, 0.98, 1.0])!)
    drawFourPointStar(in: ctx, center: CGPoint(x: 780, y: 742), outerRadius: 68, innerRatio: 0.24)
    ctx.setFillColor(CGColor(colorSpace: cs, components: [0.90, 0.96, 1.0, 0.88])!)
    drawFourPointStar(in: ctx, center: CGPoint(x: 842, y: 656), outerRadius: 24, innerRatio: 0.28)
    ctx.restoreGState()

    // Subtle glass inner border along squircle rim
    ctx.saveGState()
    ctx.addPath(squirclePath)
    ctx.setLineWidth(4.0)
    ctx.setStrokeColor(CGColor(colorSpace: cs, components: [1.0, 1.0, 1.0, 0.28])!)
    ctx.strokePath()
    ctx.restoreGState()

    ctx.restoreGState() // end squircle clip
    NSGraphicsContext.restoreGraphicsState()
    return rep
}

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let assetsDir = root.appendingPathComponent("assets", isDirectory: true)
let iconsetDir = assetsDir.appendingPathComponent("AppIcon.iconset", isDirectory: true)

try FileManager.default.createDirectory(at: iconsetDir, withIntermediateDirectories: true)

let slots: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

for (name, px) in slots {
    let rep = renderIcon(size: px)
    let data = rep.representation(using: .png, properties: [:])!
    try data.write(to: iconsetDir.appendingPathComponent(name))
    if px == 1024 {
        try data.write(to: assetsDir.appendingPathComponent("AppIcon-1024.png"))
    }
}

print("Generated iconset at \(iconsetDir.path)")
