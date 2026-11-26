import AppKit

enum WaveformFrames {
  static let frames: [[CGFloat]] = [
    [0.18, 0.35, 0.62, 0.85, 0.58, 0.32, 0.18, 0.30, 0.50],
    [0.25, 0.48, 0.75, 0.65, 0.35, 0.18, 0.30, 0.62, 0.88],
    [0.38, 0.68, 0.88, 0.52, 0.22, 0.30, 0.60, 0.84, 0.55],
    [0.55, 0.82, 0.62, 0.28, 0.18, 0.45, 0.78, 0.72, 0.36],
    [0.72, 0.62, 0.32, 0.18, 0.40, 0.70, 0.90, 0.55, 0.22],
    [0.82, 0.42, 0.20, 0.38, 0.68, 0.88, 0.58, 0.30, 0.18],
    [0.65, 0.28, 0.22, 0.50, 0.82, 0.72, 0.34, 0.18, 0.42],
    [0.42, 0.20, 0.38, 0.72, 0.82, 0.42, 0.18, 0.34, 0.68],
    [0.22, 0.42, 0.72, 0.82, 0.48, 0.20, 0.38, 0.70, 0.85],
    [0.30, 0.58, 0.88, 0.62, 0.28, 0.22, 0.48, 0.78, 0.62],
    [0.48, 0.78, 0.68, 0.32, 0.20, 0.42, 0.75, 0.85, 0.45],
    [0.68, 0.52, 0.25, 0.22, 0.52, 0.82, 0.68, 0.28, 0.20],
  ]
}

extension App {
  // Draw a colored raster-backed status image: template images discard their color.
  static func statusImage(
    muted: Bool?, warning: Bool, symbol: String, label: String, shortcut: String?, activity: Bool?,
    waveform: [CGFloat]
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

      let activeWaveform = activity == true && muted == false
      if activeWaveform {
        ink.setFill()
        let barWidth: CGFloat = 2
        let gap: CGFloat = 1.25
        let totalWidth = CGFloat(waveform.count) * (barWidth + gap) - gap
        let startX = (40 - totalWidth) / 2
        for (index, level) in waveform.enumerated() {
          let height = CGFloat(3) + level * CGFloat(15)
          let bar = NSBezierPath(
            roundedRect: NSRect(
              x: startX + CGFloat(index) * (barWidth + gap), y: (24 - height) / 2,
              width: barWidth, height: height),
            xRadius: 1, yRadius: 1)
          bar.fill()
        }
      } else if let glyph {
        let glyphWidthLimit: CGFloat = 20
        let scale = min(glyphWidthLimit / glyph.size.width, 20 / glyph.size.height)
        let size = NSSize(width: glyph.size.width * scale, height: glyph.size.height * scale)
        glyph.draw(
          in: NSRect(
            x: (40 - size.width) / 2, y: (24 - size.height) / 2,
            width: size.width, height: size.height))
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
