// Pipit A1 Pearl: two quota cycles + terminal, refined from the selected concept.
// Rebuilt as resolution-independent geometry for crisp, clean alpha at every size.
import AppKit

let destination = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let temporary = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
let iconset = temporary.appendingPathComponent("AppIcon.iconset", isDirectory: true)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: temporary) }

func render(_ size: Int) -> Data {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    let context = NSGraphicsContext.current!.cgContext
    context.scaleBy(x: CGFloat(size) / 1024, y: CGFloat(size) / 1024)
    context.clear(CGRect(x: 0, y: 0, width: 1024, height: 1024))
    let tile = NSBezierPath(roundedRect: NSRect(x: 52, y: 52, width: 920, height: 920), xRadius: 210, yRadius: 210)
    NSGradient(starting: NSColor(srgbRed: 0.976, green: 0.984, blue: 1, alpha: 1),
               ending: NSColor(srgbRed: 0.929, green: 0.949, blue: 0.984, alpha: 1))!.draw(in: tile, angle: -75)
    NSColor(srgbRed: 0.77, green: 0.82, blue: 0.90, alpha: 0.62).setStroke()
    tile.lineWidth = 1.5; tile.stroke()
    let ink = NSColor(srgbRed: 0.161, green: 0.212, blue: 0.302, alpha: 1)
    let ice = NSColor(srgbRed: 0.584, green: 0.682, blue: 0.816, alpha: 1)
    let small = size <= 32
    func arc(radius: CGFloat, end: CGFloat, width: CGFloat, color: NSColor) {
        color.setStroke()
        let path = NSBezierPath()
        path.appendArc(withCenter: NSPoint(x: 512, y: 512), radius: radius, startAngle: 94, endAngle: end, clockwise: false)
        path.lineWidth = width; path.lineCapStyle = .round; path.stroke()
    }
    arc(radius: 296, end: 357, width: small ? 56 : 44, color: ink)
    arc(radius: 218, end: 258, width: small ? 48 : 38, color: ice)
    ink.setStroke()
    let prompt = NSBezierPath()
    prompt.move(to: NSPoint(x: 421, y: 574)); prompt.line(to: NSPoint(x: 488, y: 512)); prompt.line(to: NSPoint(x: 421, y: 450))
    prompt.lineWidth = small ? 46 : 38; prompt.lineCapStyle = .round; prompt.lineJoinStyle = .round; prompt.stroke()
    let cursor = NSBezierPath()
    cursor.move(to: NSPoint(x: 542, y: 450)); cursor.line(to: NSPoint(x: 620, y: 450))
    cursor.lineWidth = small ? 46 : 38; cursor.lineCapStyle = .round; cursor.stroke()
    NSGraphicsContext.restoreGraphicsState()
    return bitmap.representation(using: .png, properties: [:])!
}
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let suffix = scale == 2 ? "@2x" : ""
        try render(points * scale).write(to: iconset.appendingPathComponent("icon_\(points)x\(points)\(suffix).png"))
    }
}
try render(1024).write(to: destination.appendingPathComponent("AppIcon.png"))
let process = Process()
process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
process.arguments = ["-c", "icns", iconset.path, "-o", destination.appendingPathComponent("AppIcon.icns").path]
try process.run(); process.waitUntilExit()
guard process.terminationStatus == 0 else { exit(1) }
print("Rendered application icon (PNG + ICNS)")
