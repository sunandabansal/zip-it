import AppKit

extension App {
  // Draw a colored raster-backed status image: template images discard their color.
  static func statusImage(
    muted: Bool?, warning: Bool, symbol: String, label: String, shortcut: String?, activity: Bool?
  ) -> NSImage {
    let background: NSColor
    let ink: NSColor
    if warning || muted == nil {
      background = NSColor(srgbRed: 0.90, green: 0.83, blue: 0.65, alpha: 1)
      ink = NSColor(srgbRed: 0.34, green: 0.26, blue: 0.11, alpha: 1)
    } else if muted == true {
      background = NSColor(srgbRed: 0.918, green: 0.757, blue: 0.761, alpha: 1)
      ink = NSColor(srgbRed: 0.416, green: 0.161, blue: 0.212, alpha: 1)
    } else if activity == true && muted == false {
      background = NSColor(srgbRed: 0.18, green: 0.36, blue: 0.26, alpha: 1)
      ink = NSColor(srgbRed: 0.80, green: 0.91, blue: 0.84, alpha: 1)
    } else {
      background = NSColor(srgbRed: 0.776, green: 0.867, blue: 0.816, alpha: 1)
      ink = NSColor(srgbRed: 0.157, green: 0.325, blue: 0.239, alpha: 1)
    }
    let config = NSImage.SymbolConfiguration(pointSize: 17, weight: .medium)
      .applying(NSImage.SymbolConfiguration(paletteColors: [ink]))
    let fallbackSymbol = muted == true ? "mic.slash.fill" : "mic.fill"
    let glyph =
      (NSImage(systemSymbolName: symbol, accessibilityDescription: label)
      ?? NSImage(systemSymbolName: fallbackSymbol, accessibilityDescription: label))?
      .withSymbolConfiguration(config)
    let shortcutAttrs: [NSAttributedString.Key: Any] = [
      .font: NSFont.monospacedSystemFont(ofSize: 10, weight: .semibold),
      .foregroundColor: muted == true
        ? NSColor(srgbRed: 0.65, green: 0.53, blue: 0.55, alpha: 1)
        : NSColor(srgbRed: 0.56, green: 0.64, blue: 0.59, alpha: 1),
    ]
    let shortcutWidth =
      shortcut.map { max(32, ($0 as NSString).size(withAttributes: shortcutAttrs).width + 15) } ?? 0
    let totalWidth = 40 + shortcutWidth
    let image = NSImage(size: NSSize(width: totalWidth, height: 24), flipped: false) { _ in
      let outer = NSBezierPath(
        roundedRect: NSRect(x: 0, y: 0, width: totalWidth, height: 24), xRadius: 12, yRadius: 12)
      if shortcut == nil {
        background.setFill()
      } else {
        (muted == true
          ? NSColor(srgbRed: 0.090, green: 0.061, blue: 0.067, alpha: 1)
          : NSColor(srgbRed: 0.058, green: 0.079, blue: 0.067, alpha: 1)).setFill()
      }
      outer.fill()

      // The colored microphone capsule sits flush on the left side of the dark track.
      let thumb = NSBezierPath(
        roundedRect: NSRect(x: 0, y: 0, width: 40, height: 24), xRadius: 12, yRadius: 12)
      background.setFill()
      thumb.fill()

      if let glyph {
        let activeWave = activity == true && muted == false
        let glyphWidthLimit: CGFloat = activeWave ? 13 : 20
        let scale = min(glyphWidthLimit / glyph.size.width, 20 / glyph.size.height)
        let size = NSSize(width: glyph.size.width * scale, height: glyph.size.height * scale)
        glyph.draw(
          in: NSRect(
            x: (40 - size.width) / 2, y: (24 - size.height) / 2,
            width: size.width, height: size.height))
      }
      if activity == true && muted == false {
        // Bracket the mic with short sound waves; these show activity, not voice amplitude.
        ink.setStroke()
        let waves = NSBezierPath()
        waves.lineWidth = 1.15
        waves.move(to: NSPoint(x: 14, y: 7))
        waves.curve(
          to: NSPoint(x: 14, y: 17), controlPoint1: NSPoint(x: 10.5, y: 9),
          controlPoint2: NSPoint(x: 10.5, y: 15))
        waves.move(to: NSPoint(x: 26, y: 7))
        waves.curve(
          to: NSPoint(x: 26, y: 17), controlPoint1: NSPoint(x: 29.5, y: 9),
          controlPoint2: NSPoint(x: 29.5, y: 15))
        waves.move(to: NSPoint(x: 11, y: 5))
        waves.curve(
          to: NSPoint(x: 11, y: 19), controlPoint1: NSPoint(x: 6.5, y: 8),
          controlPoint2: NSPoint(x: 6.5, y: 16))
        waves.move(to: NSPoint(x: 29, y: 5))
        waves.curve(
          to: NSPoint(x: 29, y: 19), controlPoint1: NSPoint(x: 33.5, y: 8),
          controlPoint2: NSPoint(x: 33.5, y: 16))
        waves.stroke()
      }
      if let shortcut {
        let text = shortcut.lowercased() as NSString
        let size = text.size(withAttributes: shortcutAttrs)
        // A faint highlight above a softly darkened glyph gives the label a pressed-in look.
        let highlight: [NSAttributedString.Key: Any] = [
          .font: shortcutAttrs[.font]!,
          .foregroundColor: NSColor.white.withAlphaComponent(0.10),
        ]
        let x = 40 + (shortcutWidth - size.width) / 2
        text.draw(at: NSPoint(x: x, y: (24 - size.height) / 2 + 0.45), withAttributes: highlight)
        text.draw(
          at: NSPoint(x: x, y: (24 - size.height) / 2 - 0.35), withAttributes: shortcutAttrs)
      }
      return true
    }
    image.isTemplate = false
    image.accessibilityDescription = label + (shortcut.map { ", shortcut \($0)" } ?? "")
    return image
  }
}
