// Draws Dormer's icon: a lit attic window on a roof. Usage: swift make-icon.swift OUTPUT.iconset
import AppKit

let out = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

func draw(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let c = NSGraphicsContext.current!.cgContext
    c.scaleBy(x: CGFloat(px) / 1024, y: CGFloat(px) / 1024)
    func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> NSColor { NSColor(red: r / 255, green: g / 255, blue: b / 255, alpha: 1) }
    func poly(_ p: [(CGFloat, CGFloat)], _ fill: NSColor) {
        let path = NSBezierPath(); path.move(to: NSPoint(x: p[0].0, y: p[0].1))
        p.dropFirst().forEach { path.line(to: NSPoint(x: $0.0, y: $0.1)) }
        path.close(); fill.setFill(); path.fill()
    }
    let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)
    tile.addClip()
    NSGradient(starting: color(24, 28, 66), ending: color(82, 74, 160))!.draw(in: NSRect(x: 100, y: 100, width: 824, height: 824), angle: 270)
    for (x, y, r) in [(250, 800, 9), (770, 830, 11), (840, 690, 7), (190, 640, 7), (650, 880, 6)] as [(CGFloat, CGFloat, CGFloat)] {
        NSColor.white.withAlphaComponent(0.85).setFill(); NSBezierPath(ovalIn: NSRect(x: x, y: y, width: r * 2, height: r * 2)).fill()
    }
    poly([(100, 100), (924, 100), (924, 330), (100, 470)], color(58, 50, 84))      // roof
    poly([(300, 250), (724, 250), (724, 600), (300, 600)], color(236, 230, 220))   // walls
    poly([(236, 572), (788, 572), (512, 806)], color(200, 92, 74))                 // gable
    poly([(306, 600), (718, 600), (512, 772)], color(236, 230, 220))
    let glass = NSRect(x: 366, y: 306, width: 292, height: 292)
    NSGradient(starting: color(255, 176, 66), ending: color(255, 226, 140))!.draw(in: glass, angle: 90)
    color(96, 70, 70).setStroke()
    let frame = NSBezierPath(rect: glass); frame.lineWidth = 24; frame.stroke()
    let bars = NSBezierPath(); bars.lineWidth = 20
    bars.move(to: NSPoint(x: glass.midX, y: glass.minY)); bars.line(to: NSPoint(x: glass.midX, y: glass.maxY))
    bars.move(to: NSPoint(x: glass.minX, y: glass.midY)); bars.line(to: NSPoint(x: glass.maxX, y: glass.midY)); bars.stroke()
    return rep.representation(using: .png, properties: [:])!
}
for size in [16, 32, 128, 256, 512] {
    try draw(size).write(to: out.appendingPathComponent("icon_\(size)x\(size).png"))
    try draw(size * 2).write(to: out.appendingPathComponent("icon_\(size)x\(size)@2x.png"))
}
