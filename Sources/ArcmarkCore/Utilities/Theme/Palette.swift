import AppKit

/// Colors that depend on light or dark mode and on the current workspace.
///
/// They are plain colors, resolved when read, so layers can use them directly.
/// When the appearance changes, the app rebuilds its views (see `AppDelegate`).
enum Palette {
    static var isDark = false
    /// The current workspace's color, for selections and small highlights.
    static var accent = WorkspaceColorId.defaultColor().color

    /// Text and icons.
    static var ink: NSColor { isDark ? rgb(0xF1F1F4) : rgb(0x1D1D22) }
    /// Text on an `ink` background.
    static var onInk: NSColor { isDark ? rgb(0x1D1D22) : .white }
    /// The card that holds the content.
    static var surface: NSColor { isDark ? rgb(0x202024) : .white }
    /// Popovers above the card.
    static var raised: NSColor { isDark ? rgb(0x2A2A2F) : .white }
    static var secondaryText: NSColor { ink.withAlphaComponent(0.58) }
    static var hairline: NSColor { ink.withAlphaComponent(isDark ? 0.12 : 0.09) }
    /// Quiet fills: fields, chips, grouped settings.
    static var fill: NSColor { ink.withAlphaComponent(isDark ? 0.07 : 0.045) }
    static var hover: NSColor { ink.withAlphaComponent(isDark ? 0.08 : 0.05) }
    static var selection: NSColor { accent.withAlphaComponent(isDark ? 0.28 : 0.2) }
    /// The selected workspace in the sidebar.
    static var sidebarSelection: NSColor { isDark ? NSColor.white.withAlphaComponent(0.12) : .white }

    /// The window around the card, lightly tinted with a workspace color.
    static func window(tint: NSColor?) -> NSColor {
        let base = isDark ? rgb(0x141417) : rgb(0xF0F0F3)
        guard let tint else { return base }
        return base.blended(withFraction: isDark ? 0.08 : 0.1, of: tint) ?? base
    }

    static func rgb(_ hex: Int) -> NSColor {
        NSColor(srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

extension NSView {
    /// A soft shadow for things that float above the content.
    func addFloatingShadow(opacity: Float = 0.18, radius: CGFloat = 18, y: CGFloat = -6) {
        wantsLayer = true
        layer?.masksToBounds = false
        layer?.shadowColor = NSColor.black.cgColor
        layer?.shadowOpacity = Palette.isDark ? min(1, opacity * 2.5) : opacity
        layer?.shadowRadius = radius
        layer?.shadowOffset = CGSize(width: 0, height: y)
    }
}
