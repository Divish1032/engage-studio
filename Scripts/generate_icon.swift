import AppKit
import Foundation

// Renders a crisp macOS-style rounded-rect icon representing Engage Studio:
// deep slate-indigo gradient backdrop, layered chat bubble + spark/pen accent.
func renderIcon(size: Int) -> NSImage {
    let s = CGFloat(size)
    let image = NSImage(size: NSSize(width: s, height: s))
    image.lockFocus()

    guard let ctx = NSGraphicsContext.current?.cgContext else {
        image.unlockFocus()
        return image
    }

    let rect = CGRect(x: 0, y: 0, width: s, height: s)
    let inset = s * 0.08
    let tileRect = rect.insetBy(dx: inset, dy: inset)
    let cornerRadius = tileRect.width * 0.225
    let tilePath = CGPath(roundedRect: tileRect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)

    // Drop shadow
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.015), blur: s * 0.04, color: NSColor.black.withAlphaComponent(0.32).cgColor)
    ctx.addPath(tilePath)
    ctx.setFillColor(NSColor(calibratedRed: 0.08, green: 0.09, blue: 0.14, alpha: 1.0).cgColor)
    ctx.fillPath()
    ctx.restoreGState()

    // Clip to rounded square and draw rich gradient
    ctx.saveGState()
    ctx.addPath(tilePath)
    ctx.clip()

    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let bgColors = [
        NSColor(calibratedRed: 0.10, green: 0.11, blue: 0.19, alpha: 1.0).cgColor,
        NSColor(calibratedRed: 0.16, green: 0.12, blue: 0.28, alpha: 1.0).cgColor,
        NSColor(calibratedRed: 0.07, green: 0.16, blue: 0.27, alpha: 1.0).cgColor
    ] as CFArray
    if let bgGradient = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 0.55, 1.0]) {
        ctx.drawLinearGradient(
            bgGradient,
            start: CGPoint(x: tileRect.minX, y: tileRect.maxY),
            end: CGPoint(x: tileRect.maxX, y: tileRect.minY),
            options: []
        )
    }

    // Subtle warm radial glow in top-right corner
    let glowColors = [
        NSColor(calibratedRed: 1.0, green: 0.36, blue: 0.18, alpha: 0.42).cgColor,
        NSColor(calibratedRed: 1.0, green: 0.36, blue: 0.18, alpha: 0.0).cgColor
    ] as CFArray
    if let glow = CGGradient(colorsSpace: colorSpace, colors: glowColors, locations: [0.0, 1.0]) {
        ctx.drawRadialGradient(
            glow,
            startCenter: CGPoint(x: tileRect.maxX - tileRect.width * 0.18, y: tileRect.maxY - tileRect.height * 0.18),
            startRadius: 0,
            endCenter: CGPoint(x: tileRect.maxX - tileRect.width * 0.18, y: tileRect.maxY - tileRect.height * 0.18),
            endRadius: tileRect.width * 0.65,
            options: []
        )
    }

    // Back subtle speech bubble (indigo-blue)
    let backBubble = CGMutablePath()
    let bbRect = CGRect(x: s * 0.29, y: s * 0.36, width: s * 0.48, height: s * 0.38)
    backBubble.addRoundedRect(in: bbRect, cornerWidth: s * 0.10, cornerHeight: s * 0.10)
    ctx.saveGState()
    ctx.addPath(backBubble)
    ctx.setFillColor(NSColor(calibratedRed: 0.24, green: 0.56, blue: 0.98, alpha: 0.30).cgColor)
    ctx.fillPath()
    ctx.setStrokeColor(NSColor(calibratedRed: 0.52, green: 0.78, blue: 1.0, alpha: 0.42).cgColor)
    ctx.setLineWidth(max(1.0, s * 0.012))
    ctx.addPath(backBubble)
    ctx.strokePath()
    ctx.restoreGState()

    // Foreground crisp speech bubble
    let fgRect = CGRect(x: s * 0.21, y: s * 0.27, width: s * 0.50, height: s * 0.38)
    let fgPath = CGMutablePath()
    fgPath.addRoundedRect(in: fgRect, cornerWidth: s * 0.10, cornerHeight: s * 0.10)
    // Tail pointing bottom-left
    fgPath.move(to: CGPoint(x: fgRect.minX + s * 0.08, y: fgRect.minY + s * 0.02))
    fgPath.addLine(to: CGPoint(x: fgRect.minX + s * 0.03, y: fgRect.minY - s * 0.075))
    fgPath.addLine(to: CGPoint(x: fgRect.minX + s * 0.18, y: fgRect.minY + s * 0.02))
    fgPath.closeSubpath()

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.02), blur: s * 0.04, color: NSColor.black.withAlphaComponent(0.35).cgColor)
    ctx.addPath(fgPath)
    ctx.setFillColor(NSColor.white.cgColor)
    ctx.fillPath()
    ctx.restoreGState()

    // Lines inside speech bubble (warm coral/slate writing strokes)
    let lineH = max(1.5, s * 0.036)
    let line1 = CGRect(x: fgRect.minX + s * 0.08, y: fgRect.maxY - s * 0.135, width: s * 0.32, height: lineH)
    let line2 = CGRect(x: fgRect.minX + s * 0.08, y: fgRect.maxY - s * 0.215, width: s * 0.24, height: lineH)
    let line3 = CGRect(x: fgRect.minX + s * 0.08, y: fgRect.maxY - s * 0.295, width: s * 0.16, height: lineH)

    let accentColors = [
        NSColor(calibratedRed: 1.0, green: 0.34, blue: 0.15, alpha: 1.0).cgColor,
        NSColor(calibratedRed: 0.22, green: 0.25, blue: 0.38, alpha: 0.85).cgColor,
        NSColor(calibratedRed: 0.22, green: 0.25, blue: 0.38, alpha: 0.55).cgColor
    ]
    for (r, c) in zip([line1, line2, line3], accentColors) {
        let lp = CGPath(roundedRect: r, cornerWidth: lineH / 2, cornerHeight: lineH / 2, transform: nil)
        ctx.addPath(lp)
        ctx.setFillColor(c)
        ctx.fillPath()
    }

    // Four-point spark emblem in top-right of bubble
    let cx = s * 0.72
    let cy = s * 0.67
    let outer = s * 0.125
    let inner = s * 0.036
    let spark = CGMutablePath()
    spark.move(to: CGPoint(x: cx, y: cy + outer))
    spark.addQuadCurve(to: CGPoint(x: cx + outer, y: cy), control: CGPoint(x: cx + inner, y: cy + inner))
    spark.addQuadCurve(to: CGPoint(x: cx, y: cy - outer), control: CGPoint(x: cx + inner, y: cy - inner))
    spark.addQuadCurve(to: CGPoint(x: cx - outer, y: cy), control: CGPoint(x: cx - inner, y: cy - inner))
    spark.addQuadCurve(to: CGPoint(x: cx, y: cy + outer), control: CGPoint(x: cx - inner, y: cy + inner))
    spark.closeSubpath()

    ctx.saveGState()
    ctx.addPath(spark)
    ctx.clip()
    let sparkColors = [
        NSColor(calibratedRed: 1.0, green: 0.68, blue: 0.24, alpha: 1.0).cgColor,
        NSColor(calibratedRed: 1.0, green: 0.27, blue: 0.18, alpha: 1.0).cgColor
    ] as CFArray
    if let sg = CGGradient(colorsSpace: colorSpace, colors: sparkColors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(
            sg,
            start: CGPoint(x: cx, y: cy + outer),
            end: CGPoint(x: cx, y: cy - outer),
            options: []
        )
    }
    ctx.restoreGState()

    // Crisp rim highlight
    ctx.addPath(tilePath)
    ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.18).cgColor)
    ctx.setLineWidth(max(1.0, s * 0.008))
    ctx.strokePath()

    ctx.restoreGState()
    image.unlockFocus()
    return image
}

func savePNG(_ image: NSImage, pixelSize: Int, to url: URL) throws {
    guard let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixelSize,
        pixelsHigh: pixelSize,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .calibratedRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else {
        throw NSError(domain: "IconGen", code: 1)
    }
    bitmap.size = NSSize(width: pixelSize, height: pixelSize)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    image.draw(in: NSRect(x: 0, y: 0, width: pixelSize, height: pixelSize))
    NSGraphicsContext.restoreGraphicsState()

    guard let data = bitmap.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "IconGen", code: 2)
    }
    try data.write(to: url)
}

let args = CommandLine.arguments
let outIconset = args.count > 1 ? args[1] : "build/AppIcon.iconset"
let fm = FileManager.default
let dirURL = URL(fileURLWithPath: outIconset)
try? fm.removeItem(at: dirURL)
try fm.createDirectory(at: dirURL, withIntermediateDirectories: true)

let specs: [(String, Int)] = [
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

let master = renderIcon(size: 1024)
for (name, px) in specs {
    try savePNG(master, pixelSize: px, to: dirURL.appendingPathComponent(name))
}
print("Generated iconset at \(outIconset)")
