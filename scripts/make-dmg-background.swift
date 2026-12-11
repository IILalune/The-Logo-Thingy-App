import AppKit

guard CommandLine.arguments.count == 2 else { fatalError("Expected output PNG path") }
let image = NSImage(size: NSSize(width: 640, height: 400), flipped: false) { rect in
    let night = NSColor(srgbRed: 0.085, green: 0.077, blue: 0.12, alpha: 1)
    night.setFill()
    rect.fill()
    let gold = NSColor(srgbRed: 0.98, green: 0.78, blue: 0.40, alpha: 1)
    for (x, y, radius) in [(66.0, 341.0, 1.5), (121, 285, 1), (186, 360, 1),
                            (284, 329, 1.5), (366, 363, 1), (443, 315, 1.5),
                            (540, 358, 1), (587, 287, 1.5), (326, 276, 1)] {
        gold.withAlphaComponent(0.55).setFill()
        NSBezierPath(ovalIn: NSRect(x: x, y: y, width: radius * 2, height: radius * 2)).fill()
    }
    gold.withAlphaComponent(0.88).setFill()
    NSBezierPath(ovalIn: NSRect(x: 500, y: 290, width: 48, height: 48)).fill()
    night.setFill()
    NSBezierPath(ovalIn: NSRect(x: 515, y: 303, width: 42, height: 42)).fill()
    func cloud(_ x: CGFloat, _ y: CGFloat, _ scale: CGFloat, _ alpha: CGFloat) {
        NSColor(srgbRed: 0.46, green: 0.42, blue: 0.58, alpha: alpha).setFill()
        let parts: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [(0, 0, 110, 24), (15, 6, 38, 35),
                                                               (40, 8, 45, 43), (72, 4, 35, 31)]
        for (dx, dy, w, h) in parts {
            NSBezierPath(ovalIn: NSRect(x: x + dx * scale, y: y + dy * scale,
                                       width: w * scale, height: h * scale)).fill()
        }
    }
    cloud(34, 252, 1.1, 0.18)
    cloud(350, 258, 1.2, 0.14)
    cloud(-25, 28, 1.8, 0.13)
    cloud(420, 22, 2, 0.15)
    return true
}
guard let tiff = image.tiffRepresentation, let bitmap = NSBitmapImageRep(data: tiff),
      let png = bitmap.representation(using: .png, properties: [:]) else { fatalError("Cannot create background") }
try png.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
