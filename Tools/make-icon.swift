// Draws the app icon into an .iconset folder. Usage: swift make-icon.swift <out.iconset>
import AppKit

let out = URL(fileURLWithPath: CommandLine.arguments[1])
try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

func draw(size: CGFloat) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size),
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let s = size / 1024
    // Page shape (macOS icon grid: 824pt body inside 1024 canvas)
    let rect = NSRect(x: 100 * s, y: 100 * s, width: 824 * s, height: 824 * s)
    let path = NSBezierPath(roundedRect: rect, xRadius: 185 * s, yRadius: 185 * s)
    NSGradient(colors: [NSColor(calibratedRed: 0.20, green: 0.42, blue: 0.95, alpha: 1),
                        NSColor(calibratedRed: 0.38, green: 0.25, blue: 0.85, alpha: 1)])!
        .draw(in: path, angle: -90)

    // Sidebar strip
    let side = NSBezierPath(roundedRect: NSRect(x: 170 * s, y: 190 * s, width: 170 * s, height: 644 * s),
                            xRadius: 40 * s, yRadius: 40 * s)
    NSColor.white.withAlphaComponent(0.22).setFill()
    side.fill()
    for i in 0..<5 {
        let w: CGFloat = i % 2 == 0 ? 110 : 80
        let line = NSBezierPath(roundedRect: NSRect(x: (200 + (i % 2 == 0 ? 0 : 20)) * s, y: CGFloat(740 - i * 70) * s,
                                                    width: w * s, height: 22 * s), xRadius: 11 * s, yRadius: 11 * s)
        NSColor.white.withAlphaComponent(0.85).setFill()
        line.fill()
    }

    // "M↓" mark
    let attrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 300 * s, weight: .heavy),
        .foregroundColor: NSColor.white,
    ]
    let text = NSAttributedString(string: "M↓", attributes: attrs)
    let ts = text.size()
    text.draw(at: NSPoint(x: 380 * s + (500 * s - ts.width) / 2, y: (1024 * s - ts.height) / 2))

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

for base in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let px = CGFloat(base * scale)
        let name = scale == 1 ? "icon_\(base)x\(base).png" : "icon_\(base)x\(base)@2x.png"
        try draw(size: px).write(to: out.appendingPathComponent(name))
    }
}
