import AppKit

let destination = URL(fileURLWithPath: CommandLine.arguments[1])
for size in [16, 32, 128, 256, 512] {
  for scale in [1, 2] {
    let n = size * scale
    let bitmap = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: n, pixelsHigh: n, bitsPerSample: 8, samplesPerPixel: 4,
      hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    let context = NSGraphicsContext(bitmapImageRep: bitmap)!
    NSGraphicsContext.current = context
    let cg = context.cgContext
    cg.scaleBy(x: CGFloat(n) / 1024, y: CGFloat(n) / 1024)
    let tile = NSBezierPath(
      roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 190, yRadius: 190)
    let shadow = NSShadow()
    shadow.shadowBlurRadius = 25
    shadow.shadowOffset = NSSize(width: 0, height: -12)
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.24)
    cg.saveGState()
    shadow.set()
    NSColor.orange.setFill()
    tile.fill()
    cg.restoreGState()
    let gold = NSColor(srgbRed: 1, green: 0.81, blue: 0.28, alpha: 1)
    let orange = NSColor(srgbRed: 0.99, green: 0.32, blue: 0.08, alpha: 1)
    NSGradient(starting: orange, ending: gold)!.draw(in: tile, angle: 78)
    NSColor.white.withAlphaComponent(0.43).setStroke()
    tile.lineWidth = 6
    tile.stroke()
    cg.saveGState()
    cg.clip(to: CGRect(x: 200, y: 459, width: 624, height: 400))
    NSColor.white.setFill()
    NSBezierPath(ovalIn: NSRect(x: 327, y: 275, width: 370, height: 370)).fill()
    cg.restoreGState()
    NSColor.white.setStroke()
    for i in 0...6 {
      let a = Double(i) * Double.pi / 6
      let p = NSBezierPath()
      p.move(to: NSPoint(x: 512 + cos(a) * 249, y: 476 + sin(a) * 249))
      p.line(to: NSPoint(x: 512 + cos(a) * 299, y: 476 + sin(a) * 299))
      p.lineCapStyle = .round
      p.lineWidth = 43
      p.stroke()
    }
    for (y, w) in [(383, 502), (303, 286)] {
      NSColor.white.setFill()
      NSBezierPath(
        roundedRect: NSRect(x: 512 - w / 2, y: y, width: w, height: 42), xRadius: 21, yRadius: 21
      ).fill()
    }
    NSGraphicsContext.restoreGraphicsState()
    let name = "icon_\(size)x\(size)" + (scale == 2 ? "@2x" : "") + ".png"
    try bitmap.representation(using: .png, properties: [:])!.write(
      to: destination.appendingPathComponent(name))
  }
}
