// Draws the app icon and writes it as a 1024×1024 PNG.
// Usage: swift scripts/make-icon.swift <output.png>
import AppKit

let size = 1024
guard CommandLine.arguments.count == 2 else {
    FileHandle.standardError.write("usage: make-icon.swift <output.png>\n".data(using: .utf8)!)
    exit(2)
}

let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8, samplesPerPixel: 4,
    hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let context = NSGraphicsContext.current!.cgContext

// The plate: the standard macOS icon shape, 824 pt inside a 1024 pt canvas.
let plate = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)
context.saveGState()
context.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: NSColor.black.withAlphaComponent(0.3).cgColor)
NSColor.black.setFill()
plate.fill()
context.restoreGState()
NSGradient(
    starting: NSColor(srgbRed: 0.42, green: 0.64, blue: 1.00, alpha: 1),
    ending: NSColor(srgbRed: 0.22, green: 0.30, blue: 0.86, alpha: 1))!
    .draw(in: plate, angle: -90)

// Two arrows: up for the mouse, down for the trackpad.
func arrow(x: CGFloat, from: CGFloat, to: CGFloat, alpha: CGFloat) {
    let head: CGFloat = to > from ? -110 : 110
    let path = NSBezierPath()
    path.move(to: NSPoint(x: x, y: from))
    path.line(to: NSPoint(x: x, y: to))
    path.move(to: NSPoint(x: x - 110, y: to + head))
    path.line(to: NSPoint(x: x, y: to))
    path.line(to: NSPoint(x: x + 110, y: to + head))
    path.lineWidth = 72
    path.lineCapStyle = .round
    path.lineJoinStyle = .round
    NSColor.white.withAlphaComponent(alpha).setStroke()
    path.stroke()
}
arrow(x: 388, from: 330, to: 694, alpha: 1)
arrow(x: 636, from: 694, to: 330, alpha: 0.72)

NSGraphicsContext.current = nil
try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
