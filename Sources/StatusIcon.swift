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
      .foregroundColor: muted == true
        ? NSColor(srgbRed: 0.59, green: 0.46, blue: 0.48, alpha: 1)
        : NSColor(srgbRed: 0.49, green: 0.58, blue: 0.53, alpha: 1),
    ]
    let shortcutWidth =
      shortcut.map {
        max(31, min(52, ($0 as NSString).size(withAttributes: shortcutAttrs).width + 13))
      } ?? 0
    let totalWidth = 40 + (shortcut == nil ? 0 : shortcutWidth - 5)
    let image = NSImage(size: NSSize(width: totalWidth, height: 24), flipped: false) { _ in
      background.setFill()
      NSBezierPath(
        roundedRect: NSRect(x: 0, y: 0, width: totalWidth, height: 24), xRadius: 12, yRadius: 12
      ).fill()
      if let glyph {
        let scale = min(20 / glyph.size.width, 20 / glyph.size.height)
        let size = NSSize(width: glyph.size.width * scale, height: glyph.size.height * scale)
        glyph.draw(
          in: NSRect(
            x: (40 - size.width) / 2, y: (24 - size.height) / 2, width: size.width,
            height: size.height))
      }
      if let shortcut {
        let text = shortcut.lowercased() as NSString
        let segmentWidth = shortcutWidth - 8
        let segment = NSRect(x: 40.5, y: 2.5, width: segmentWidth, height: 19)
        let segmentPath = NSBezierPath(roundedRect: segment, xRadius: 9.5, yRadius: 9.5)
        let segmentColor =
          muted == true
          ? NSColor(srgbRed: 0.095, green: 0.064, blue: 0.070, alpha: 1)
          : NSColor(srgbRed: 0.061, green: 0.084, blue: 0.071, alpha: 1)
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.38)
        shadow.shadowBlurRadius = 2
        shadow.shadowOffset = NSSize(width: 0, height: -1)
        NSGraphicsContext.saveGraphicsState()
        shadow.set()
        NSGradient(
          starting: segmentColor.blended(withFraction: 0.10, of: .white)!, ending: segmentColor)!
          .draw(in: segmentPath, angle: -90)
        NSGraphicsContext.restoreGraphicsState()
        segmentPath.lineWidth = 0.7
        NSColor.white.withAlphaComponent(0.09).setStroke()
        segmentPath.stroke()
        let size = text.size(withAttributes: shortcutAttrs)
        let engravedHighlight: [NSAttributedString.Key: Any] = [
          .font: shortcutAttrs[.font]!,
          .foregroundColor: NSColor.white.withAlphaComponent(0.14),
        ]
        text.draw(
          at: NSPoint(x: segment.midX - size.width / 2, y: segment.midY - size.height / 2 + 0.5),
          withAttributes: engravedHighlight)
        text.draw(
          at: NSPoint(x: segment.midX - size.width / 2, y: segment.midY - size.height / 2 - 0.4),
          withAttributes: shortcutAttrs)
      }
      return true
    }
    image.isTemplate = false
    image.accessibilityDescription = label + (shortcut.map { ", shortcut \($0)" } ?? "")
    return image
  }
}
