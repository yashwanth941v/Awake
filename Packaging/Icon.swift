import AppKit

let destination = URL(fileURLWithPath: CommandLine.arguments[1])
// Use the exact active menu glyph, including its eye cutouts.
let symbol = try String(contentsOfFile:
  "Packaging/Symbols.xcassets/AwakeLaptopActive.symbolset/AwakeLaptopActive.svg", encoding: .utf8)
guard let regular = symbol.split(separator: "\n").first(where: { $0.contains("id=\"Regular-S\"") }),
  let start = regular.range(of: "<path "), let end = regular.range(of: "/>") else {
  fatalError("Missing regular Awake laptop path")
}
let svg = """
<svg xmlns="http://www.w3.org/2000/svg" width="696" height="456" viewBox="0 -74 116 76">
<g fill="white" fill-rule="evenodd">\(regular[start.lowerBound..<end.upperBound])</g>
</svg>
"""
guard let glyph = NSImage(data: Data(svg.utf8)) else { fatalError("Invalid laptop glyph") }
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
    glyph.draw(in: NSRect(x: 193, y: 303, width: 638, height: 418))
    NSGraphicsContext.restoreGraphicsState()
    let name = "icon_\(size)x\(size)" + (scale == 2 ? "@2x" : "") + ".png"
    try bitmap.representation(using: .png, properties: [:])!.write(
      to: destination.appendingPathComponent(name))
  }
}
