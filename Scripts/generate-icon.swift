#!/usr/bin/env swift
// Generates the KeFan twin-fan icon at every macOS app icon size.

import AppKit

private struct Palette {
    static let backgroundTop = NSColor(red: 0.075, green: 0.16, blue: 0.22, alpha: 1)
    static let backgroundBottom = NSColor(red: 0.025, green: 0.07, blue: 0.12, alpha: 1)
    static let housing = NSColor(red: 0.055, green: 0.12, blue: 0.17, alpha: 1)
    static let left = NSColor(red: 0.32, green: 0.91, blue: 0.78, alpha: 1)
    static let right = NSColor(red: 0.40, green: 0.67, blue: 1.0, alpha: 1)
}

private func point(_ x: CGFloat, _ y: CGFloat, angle: CGFloat,
                   centerX: CGFloat, centerY: CGFloat, radius: CGFloat) -> NSPoint {
    let x = x * radius
    let y = y * radius
    return NSPoint(x: centerX + x * cos(angle) - y * sin(angle),
                   y: centerY + x * sin(angle) + y * cos(angle))
}

private func drawFan(centerX: CGFloat, centerY: CGFloat, radius: CGFloat,
                     color: NSColor, pixels: CGFloat) {
    let housingRect = NSRect(x: centerX - radius, y: centerY - radius,
                             width: radius * 2, height: radius * 2)
    let ring = NSBezierPath(ovalIn: housingRect)
    Palette.housing.setFill()
    ring.fill()
    ring.lineWidth = max(0.8, pixels * 0.012)
    color.withAlphaComponent(0.8).setStroke()
    ring.stroke()

    let bladeColor = color.withAlphaComponent(0.97)
    bladeColor.setFill()
    for index in 0..<3 {
        let angle = CGFloat(index) * (2 * .pi / 3)
        func p(_ x: CGFloat, _ y: CGFloat) -> NSPoint {
            point(x, y, angle: angle, centerX: centerX, centerY: centerY,
                  radius: radius * 0.83)
        }
        let blade = NSBezierPath()
        blade.move(to: p(0.12, 0.05))
        blade.curve(to: p(0.42, 0.73),
                    controlPoint1: p(0.39, 0.16), controlPoint2: p(0.47, 0.48))
        blade.curve(to: p(-0.16, 0.85),
                    controlPoint1: p(0.39, 0.94), controlPoint2: p(0.08, 1.02))
        blade.curve(to: p(-0.10, 0.18),
                    controlPoint1: p(-0.39, 0.67), controlPoint2: p(-0.30, 0.36))
        blade.close()
        blade.fill()
    }

    let hubRadius = radius * 0.18
    let hub = NSBezierPath(ovalIn: NSRect(x: centerX - hubRadius,
                                         y: centerY - hubRadius,
                                         width: hubRadius * 2,
                                         height: hubRadius * 2))
    Palette.backgroundBottom.setFill()
    hub.fill()
    hub.lineWidth = max(0.5, pixels * 0.005)
    color.withAlphaComponent(0.9).setStroke()
    hub.stroke()
}

private func renderIcon(pixels: Int) -> NSBitmapImageRep {
    let side = CGFloat(pixels)
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels,
                                  pixelsHigh: pixels, bitsPerSample: 8,
                                  samplesPerPixel: 4, hasAlpha: true,
                                  isPlanar: false, colorSpaceName: .deviceRGB,
                                  bytesPerRow: 0, bitsPerPixel: 0)!
    let context = NSGraphicsContext(bitmapImageRep: bitmap)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    NSGraphicsContext.current?.shouldAntialias = true
    NSGraphicsContext.current?.imageInterpolation = .high

    let square = NSRect(x: 0, y: 0, width: side, height: side)
    context.cgContext.clear(square)
    let background = NSBezierPath(roundedRect: square.insetBy(dx: side * 0.005,
                                                               dy: side * 0.005),
                                  xRadius: side * 0.22, yRadius: side * 0.22)
    NSGradient(starting: Palette.backgroundTop,
               ending: Palette.backgroundBottom)!.draw(in: background, angle: -90)

    let radius = side * 0.205
    drawFan(centerX: side * 0.285, centerY: side * 0.51,
            radius: radius, color: Palette.left, pixels: side)
    drawFan(centerX: side * 0.715, centerY: side * 0.51,
            radius: radius, color: Palette.right, pixels: side)

    context.flushGraphics()
    NSGraphicsContext.restoreGraphicsState()
    return bitmap
}

private func savePNG(_ bitmap: NSBitmapImageRep, to path: String) throws {
    guard let png = bitmap.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "KeFanIcon", code: 1)
    }
    try png.write(to: URL(fileURLWithPath: path))
}

let iconsetPath = "KeFan.iconset"
try? FileManager.default.removeItem(atPath: iconsetPath)
try FileManager.default.createDirectory(atPath: iconsetPath,
                                        withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    try savePNG(renderIcon(pixels: size),
                to: "\(iconsetPath)/icon_\(size)x\(size).png")
    try savePNG(renderIcon(pixels: size * 2),
                to: "\(iconsetPath)/icon_\(size)x\(size)@2x.png")
}
try savePNG(renderIcon(pixels: 1024), to: "docs/images/kefan-logo.png")
print("Generated \(iconsetPath) and docs/images/kefan-logo.png")
