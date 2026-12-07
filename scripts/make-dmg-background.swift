// Draws the background of the disk image window.
// Usage: swift scripts/make-dmg-background.swift <output.png> <scale>
//
// Coordinates are in points from the top-left corner of a 640×400 window and
// must stay in step with the icon positions in scripts/make-dmg.sh.
import AppKit

// Taller than the window, so a different title bar height never shows an edge.
let width: CGFloat = 640, height: CGFloat = 440
let appCenter = CGPoint(x: 170, y: 200), applicationsCenter = CGPoint(x: 470, y: 200)

guard CommandLine.arguments.count == 3, let scale = Double(CommandLine.arguments[2]).map({ CGFloat($0) }) else {
    FileHandle.standardError.write("usage: make-dmg-background.swift <output.png> <scale>\n".data(using: .utf8)!)
    exit(2)
}

let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: Int(width * scale), pixelsHigh: Int(height * scale), bitsPerSample: 8,
    samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
let cg = NSGraphicsContext(bitmapImageRep: rep)!.cgContext
cg.translateBy(x: 0, y: height * scale)
cg.scaleBy(x: scale, y: -scale)
NSGraphicsContext.current = NSGraphicsContext(cgContext: cg, flipped: true)

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(
        srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

func glow(at center: CGPoint, radius: CGFloat, _ tint: NSColor) {
    let colors = [tint.cgColor, tint.withAlphaComponent(0).cgColor] as CFArray
    let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors, locations: [0, 1])!
    cg.drawRadialGradient(gradient, startCenter: center, startRadius: 0, endCenter: center, endRadius: radius, options: [])
}

func text(_ string: String, centerX: CGFloat, top: CGFloat, size: CGFloat, weight: NSFont.Weight, _ tint: NSColor, kern: CGFloat = 0) {
    let attributed = NSAttributedString(string: string, attributes: [
        .font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: tint, .kern: kern,
    ])
    let bounds = attributed.size()
    attributed.draw(at: NSPoint(x: centerX - bounds.width / 2, y: top))
}

// Night-blue backdrop with a soft light behind each icon.
NSGradient(starting: color(0x1B2140), ending: color(0x0C1020))!
    .draw(in: NSRect(x: 0, y: 0, width: width, height: height), angle: 90)
glow(at: CGPoint(x: width / 2, y: -40), radius: 420, color(0x4F6FE8, 0.30))
glow(at: appCenter, radius: 130, color(0x6BA3FF, 0.22))
glow(at: applicationsCenter, radius: 130, color(0x6BA3FF, 0.22))

// Heading.
text("GoodScroll", centerX: width / 2, top: 34, size: 26, weight: .semibold, color(0xF2F4FB))
text("Drag the app onto the Applications folder", centerX: width / 2, top: 70, size: 13, weight: .regular, color(0xA3ADCC))

// Between the icons: a scroll bar being scrolled towards Applications. A
// track, a thumb that has travelled to its right end leaving a trail, and
// chevrons that carry the motion on.
let barLeft = appCenter.x + 80, barRight = applicationsCenter.x - 130, y = appCenter.y
let track = NSRect(x: barLeft, y: y - 5, width: barRight - barLeft, height: 10)
color(0xFFFFFF, 0.10).setFill()
NSBezierPath(roundedRect: track, xRadius: 5, yRadius: 5).fill()

let thumbWidth: CGFloat = 40
let trail = NSRect(x: barLeft, y: y - 5, width: track.width - thumbWidth / 2, height: 10)
cg.saveGState()
NSBezierPath(roundedRect: track, xRadius: 5, yRadius: 5).addClip()
NSGradient(starting: color(0x7FB0FF, 0), ending: color(0x7FB0FF, 0.55))!.draw(in: trail, angle: 0)
cg.restoreGState()

cg.saveGState()
cg.setShadow(offset: .zero, blur: 16, color: color(0x6BA3FF, 0.7).cgColor)
color(0x8DB9FF).setFill()
NSBezierPath(roundedRect: NSRect(x: barRight - thumbWidth, y: y - 8, width: thumbWidth, height: 16), xRadius: 8, yRadius: 8).fill()
cg.restoreGState()

for (offset, alpha) in [(CGFloat(16), CGFloat(0.55)), (CGFloat(38), CGFloat(1.0))] {
    let tip = barRight + offset + 14
    let chevron = NSBezierPath()
    chevron.move(to: NSPoint(x: tip - 14, y: y - 16))
    chevron.line(to: NSPoint(x: tip, y: y))
    chevron.line(to: NSPoint(x: tip - 14, y: y + 16))
    chevron.lineWidth = 8
    chevron.lineCapStyle = .round
    chevron.lineJoinStyle = .round
    cg.saveGState()
    cg.setShadow(offset: .zero, blur: 14, color: color(0x6BA3FF, 0.5 * alpha).cgColor)
    color(0x8DB9FF, alpha).setStroke()
    chevron.stroke()
    cg.restoreGState()
}

// A plate behind each icon label. Finder draws labels black in light mode and
// white in dark mode; this blue is readable under both.
for center in [appCenter, applicationsCenter] {
    let plate = NSRect(x: center.x - 70, y: center.y + 60, width: 140, height: 28)
    color(0x4770DC).setFill()
    NSBezierPath(roundedRect: plate, xRadius: 14, yRadius: 14).fill()
}

// Footer.
color(0xFFFFFF, 0.08).setFill()
NSRect(x: 60, y: 334, width: width - 120, height: 1).fill()
text("Then open GoodScroll and allow Input Monitoring when macOS asks", centerX: width / 2, top: 352, size: 12, weight: .regular, color(0x8B96B8))

NSGraphicsContext.current = nil
try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
