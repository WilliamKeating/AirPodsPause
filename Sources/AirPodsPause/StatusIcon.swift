import AppKit

enum StatusIcon {
  static let idle = image(paused: false)
  static let paused = image(paused: true)

  static func image(paused filled: Bool) -> NSImage {
    let icon = NSImage(size: NSSize(width: 20, height: 18), flipped: false) { _ in
      NSGraphicsContext.saveGraphicsState()
      defer { NSGraphicsContext.restoreGraphicsState() }
      NSColor.black.set()
      func bar(_ x: Double, _ y: Double, _ width: Double, _ height: Double, r: Double = 1) {
        NSBezierPath(
          roundedRect: NSRect(x: x, y: y, width: width, height: height), xRadius: r, yRadius: r
        ).fill()
      }
      guard
        let bud = NSImage(systemSymbolName: "airpodpro.right", accessibilityDescription: nil)?
          .withSymbolConfiguration(.init(pointSize: 16, weight: .medium))
      else { return false }
      let w = 18 * bud.size.width / bud.size.height
      bud.draw(in: NSRect(x: -0.75, y: 0, width: w, height: 18))
      if filled {
        bar(11.5, 2, 8.5, 14, r: 2.5)
        NSGraphicsContext.current?.compositingOperation = .destinationOut
        bar(13, 5, 1.8, 8, r: 0.55)
        bar(16.75, 5, 1.8, 8, r: 0.55)
      } else {
        bar(12.25, 4, 2.5, 10, r: 0.85)
        bar(16.75, 4, 2.5, 10, r: 0.85)
      }
      return true
    }
    icon.isTemplate = true
    icon.accessibilityDescription = filled ? "AirPods Pause active" : "AirPods Pause off"
    return icon
  }
}
