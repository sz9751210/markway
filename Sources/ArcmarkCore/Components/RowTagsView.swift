import AppKit

/// Draws a bookmark's tags as pills. Tags that do not fit are counted in a last pill.
final class RowTagsView: NSView {
    private static let font = NSFont.systemFont(ofSize: 11, weight: .medium)
    private static let height: CGFloat = 20
    private static let gap: CGFloat = 5
    private static let padding: CGFloat = 8

    var tags: [String] = [] {
        didSet {
            guard tags != oldValue else { return }
            setAccessibilityLabel(tags.isEmpty ? nil : tr("標籤 ", "Tags: ") + tags.joined(separator: "、"))
            invalidateIntrinsicContentSize()
            needsDisplay = true
        }
    }

    override var intrinsicContentSize: NSSize {
        NSSize(width: Self.width(of: tags), height: Self.height)
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        let shown = Self.fitting(tags, width: bounds.width)
        var x = bounds.maxX - Self.width(of: shown)
        for tag in shown {
            let width = Self.pillWidth(tag)
            let pill = NSRect(x: x, y: bounds.midY - Self.height / 2, width: width, height: Self.height)
            Palette.fill.setFill()
            NSBezierPath(roundedRect: pill, xRadius: 6, yRadius: 6).fill()
            let text = Self.text(tag)
            text.draw(at: NSPoint(x: pill.minX + Self.padding, y: pill.midY - text.size().height / 2))
            x += width + Self.gap
        }
    }

    /// The tags to draw in `width`, ending with "+2" when two are left out.
    static func fitting(_ tags: [String], width available: CGFloat) -> [String] {
        // Half a point covers rounding by the layout engine.
        guard width(of: tags) > available + 0.5 else { return tags }
        for count in stride(from: tags.count - 1, through: 0, by: -1) {
            let shown = Array(tags.prefix(count)) + ["+\(tags.count - count)"]
            if width(of: shown) <= available + 0.5 { return shown }
        }
        return []
    }

    private static func width(of tags: [String]) -> CGFloat {
        tags.reduce(0) { $0 + pillWidth($1) } + CGFloat(max(0, tags.count - 1)) * gap
    }

    private static func pillWidth(_ tag: String) -> CGFloat {
        ceil(text(tag).size().width) + padding * 2
    }

    private static func text(_ tag: String) -> NSAttributedString {
        NSAttributedString(string: tag, attributes: [.font: font, .foregroundColor: Palette.secondaryText])
    }
}
