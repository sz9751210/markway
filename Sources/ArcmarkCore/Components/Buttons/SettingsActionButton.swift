import AppKit

/// A full-width settings row that does something when clicked. Shows a spinner while loading.
final class SettingsActionButton: BaseControl {
    private(set) var isLoading = false
    private let spinner = NSProgressIndicator()
    private let arrow = NSImageView()

    // Menus open below the button.
    override var isFlipped: Bool { true }

    init(title: String, symbol: String) {
        super.init(frame: .zero)
        let icon = NSImageView(image: NSImage(systemSymbolName: symbol, accessibilityDescription: nil) ?? NSImage())
        icon.symbolConfiguration = .init(pointSize: 13, weight: .medium)
        icon.contentTintColor = Palette.secondaryText
        let label = NSTextField(labelWithString: title)
        label.font = .systemFont(ofSize: 13)
        label.textColor = Palette.ink
        label.lineBreakMode = .byTruncatingTail
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        arrow.image = NSImage(systemSymbolName: "chevron.right", accessibilityDescription: nil)
        arrow.symbolConfiguration = .init(pointSize: 10, weight: .semibold)
        arrow.contentTintColor = Palette.ink.withAlphaComponent(0.3)
        spinner.style = .spinning
        spinner.controlSize = .small
        spinner.isDisplayedWhenStopped = false

        for view in [icon, label, arrow, spinner] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
            view.centerYAnchor.constraint(equalTo: centerYAnchor).isActive = true
        }
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 42),
            icon.centerXAnchor.constraint(equalTo: leadingAnchor, constant: 23),
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 42),
            label.trailingAnchor.constraint(lessThanOrEqualTo: arrow.leadingAnchor, constant: -8),
            arrow.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
            spinner.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12)
        ])
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(title)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setLoading(_ loading: Bool) {
        isLoading = loading
        isEnabled = !loading
        arrow.isHidden = loading
        if loading { spinner.startAnimation(nil) } else { spinner.stopAnimation(nil) }
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        super.hitTest(point) == nil ? nil : self
    }

    override func handleHoverStateChanged() { updateBackground() }
    override func handlePressedStateChanged() { updateBackground() }

    override func accessibilityPerformPress() -> Bool {
        guard isEnabled else { return false }
        performAction()
        return true
    }

    private func updateBackground() {
        let opacity: CGFloat = isPressed ? 0.1 : isHovered ? 0.05 : 0
        layer?.backgroundColor = Palette.ink.withAlphaComponent(opacity).cgColor
    }
}
