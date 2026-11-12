import AppKit

extension App {
  // Draw a colored raster-backed status image: template images discard their color.
  static func statusImage(
    muted: Bool?, warning: Bool, symbol: String, label: String, shortcut: String?
  ) -> NSImage {
    let background: NSColor
    let ink: NSColor
    if warning || muted == nil {
      background = NSColor(srgbRed: 0.90, green: 0.83, blue: 0.65, alpha: 1)
      ink = NSColor(srgbRed: 0.34, green: 0.26, blue: 0.11, alpha: 1)
    } else if muted == true {
      background = NSColor(srgbRed: 0.918, green: 0.757, blue: 0.761, alpha: 1)
      ink = NSColor(srgbRed: 0.416, green: 0.161, blue: 0.212, alpha: 1)
    } else {
      background = NSColor(srgbRed: 0.776, green: 0.867, blue: 0.816, alpha: 1)
      ink = NSColor(srgbRed: 0.157, green: 0.325, blue: 0.239, alpha: 1)
    }
    let config = NSImage.SymbolConfiguration(pointSize: 17, weight: .medium)
      .applying(NSImage.SymbolConfiguration(paletteColors: [ink]))
    let glyph = NSImage(systemSymbolName: symbol, accessibilityDescription: label)?
      .withSymbolConfiguration(config)
    let shortcutAttrs: [NSAttributedString.Key: Any] = [
      .font: NSFont.monospacedSystemFont(ofSize: 10, weight: .semibold),
      .foregroundColor: NSColor(srgbRed: 0.82, green: 0.83, blue: 0.82, alpha: 1),
    ]
    let shortcutWidth =
      shortcut.map {
        max(31, min(52, ($0 as NSString).size(withAttributes: shortcutAttrs).width + 13))
      } ?? 0
    let totalWidth = 40 + (shortcut == nil ? 0 : shortcutWidth - 5)
    let image = NSImage(size: NSSize(width: totalWidth, height: 24), flipped: false) { _ in
      background.setFill()
      NSBezierPath(roundedRect: NSRect(x: 0, y: 0, width: 40, height: 24), xRadius: 12, yRadius: 12)
        .fill()
      if let glyph {
        let scale = min(20 / glyph.size.width, 20 / glyph.size.height)
        let size = NSSize(width: glyph.size.width * scale, height: glyph.size.height * scale)
        glyph.draw(
          in: NSRect(
            x: (40 - size.width) / 2, y: (24 - size.height) / 2, width: size.width,
            height: size.height))
      }
      if let shortcut {
        let segmentX: CGFloat = 35
        let segment = NSRect(x: segmentX, y: 0, width: shortcutWidth, height: 24)
        let segmentPath = NSBezierPath(roundedRect: segment, xRadius: 12, yRadius: 12)
        let segmentColor =
          muted == true
          ? NSColor(srgbRed: 0.105, green: 0.075, blue: 0.082, alpha: 1)
          : NSColor(srgbRed: 0.070, green: 0.095, blue: 0.081, alpha: 1)
        NSGradient(
          starting: segmentColor.blended(withFraction: 0.10, of: .white)!, ending: segmentColor)!
          .draw(in: segmentPath, angle: -90)
        let seam = NSBezierPath()
        seam.move(to: NSPoint(x: 39.5, y: 5))
        seam.line(to: NSPoint(x: 39.5, y: 19))
        seam.lineWidth = 1
        NSColor.black.withAlphaComponent(0.30).setStroke()
        seam.stroke()
        (shortcut as NSString).draw(
          at: NSPoint(
            x: segmentX
              + (shortcutWidth - (shortcut as NSString).size(withAttributes: shortcutAttrs).width)
                / 2,
            y: 6.5),
          withAttributes: shortcutAttrs)
      }
      return true
    }
    image.isTemplate = false
    image.accessibilityDescription = label + (shortcut.map { ", shortcut \($0)" } ?? "")
    return image
  }
}
