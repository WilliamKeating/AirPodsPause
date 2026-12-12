import AppKit

// Draw the icon at build time. The white earpieces double as a pause symbol.
for size in [16, 32, 128, 256, 512] {
  for scale in [1, 2] {
    let pixels = size * scale
    let bitmap = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
      samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
      bytesPerRow: 0, bitsPerPixel: 0)!
    let context = NSGraphicsContext(bitmapImageRep: bitmap)!
    NSGraphicsContext.current = context
    let ratio = CGFloat(pixels) / 1024
    context.cgContext.scaleBy(x: ratio, y: ratio)
    let background = NSBezierPath(
      roundedRect: NSRect(x: 92, y: 92, width: 840, height: 840),
      xRadius: 184, yRadius: 184)
    NSGradient(
      starting: NSColor(srgbRed: 0.055, green: 0.17, blue: 0.50, alpha: 1),
      ending: NSColor(srgbRed: 0.12, green: 0.68, blue: 0.97, alpha: 1)
    )!.draw(in: background, angle: 72)
    NSColor.white.set()
    let band = NSBezierPath()
    band.lineWidth = 64
    band.lineCapStyle = .round
    band.move(to: NSPoint(x: 253, y: 392))
    band.line(to: NSPoint(x: 253, y: 505))
    band.appendArc(
      withCenter: NSPoint(x: 512, y: 505), radius: 259, startAngle: 180, endAngle: 0,
      clockwise: true)
    band.line(to: NSPoint(x: 771, y: 392))
    band.stroke()
    for x in [336, 566] {
      NSBezierPath(
        roundedRect: NSRect(x: x, y: 244, width: 122, height: 306),
        xRadius: 48, yRadius: 48
      ).fill()
    }
    NSGraphicsContext.current = nil
    let file = "icon_\(size)x\(size)\(scale == 2 ? "@2x" : "").png"
    let folder = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
    try bitmap.representation(using: .png, properties: [:])!.write(
      to: folder.appendingPathComponent(file))
  }
}
