import AppKit

extension App {
  // Draw a colored raster-backed status image: template images discard their color.
  static func statusImage(muted: Bool?, warning: Bool, symbol: String, label: String) -> NSImage {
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
    let image = NSImage(size: NSSize(width: 40, height: 24), flipped: false) { _ in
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
      return true
    }
    image.isTemplate = false
    image.accessibilityDescription = label
    return image
  }
}
