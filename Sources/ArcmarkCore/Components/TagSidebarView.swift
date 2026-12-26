import AppKit

/// The whole tag tree as a vertical list, for windows wide enough to show it beside the bookmarks.
@MainActor
final class TagSidebarView: NSView {
    static let width: CGFloat = 200

    var onToggle: ((String) -> Void)?

    private let scrollView = NSScrollView()
    private let stack = TopAlignedStackView()
    private var shown: [TagBarItem] = []

    init() {
        super.init(frame: .zero)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 2
        stack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.documentView = stack
        addSubview(scrollView)
        NSLayoutConstraint.activate([
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: scrollView.contentView.leadingAnchor),
            stack.topAnchor.constraint(equalTo: scrollView.contentView.topAnchor),
            stack.widthAnchor.constraint(equalTo: scrollView.contentView.widthAnchor),
            widthAnchor.constraint(equalToConstant: Self.width)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(_ items: [TagBarItem]) {
        guard items != shown else { return }
        shown = items
        stack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for item in items {
            let row = TagSidebarRow(item: item) { [weak self] in self?.onToggle?(item.tag) }
            stack.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }
    }
}

private final class TopAlignedStackView: NSStackView {
    override var isFlipped: Bool { true }
}

private final class TagSidebarRow: BaseControl {
    private let isOn: Bool
    private let onClick: () -> Void

    init(item: TagBarItem, onClick: @escaping () -> Void) {
        isOn = item.state == .on
        self.onClick = onClick
        super.init(frame: .zero)
        layer?.cornerRadius = ThemeConstants.CornerRadius.small
        let color = isOn ? NSColor.white : ThemeConstants.Colors.darkGray
        let name = NSTextField(labelWithString: (item.depth == 0 ? "#" : "") + item.name)
        name.font = .systemFont(ofSize: 13, weight: item.depth == 0 ? .semibold : .regular)
        name.textColor = color
        name.lineBreakMode = .byTruncatingTail
        name.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let count = NSTextField(labelWithString: "\(item.count)")
        count.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        count.textColor = color.withAlphaComponent(0.6)
        for view in [name, count] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 28),
            name.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10 + CGFloat(item.depth) * 14),
            name.centerYAnchor.constraint(equalTo: centerYAnchor),
            name.trailingAnchor.constraint(lessThanOrEqualTo: count.leadingAnchor, constant: -6),
            count.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            count.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
        toolTip = item.depth > 0 ? "#\(item.tag)" : nil
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel("標籤 \(item.tag)，\(item.count) 個連結\(isOn ? "，已選取" : "")")
        updateBackground()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func handleHoverStateChanged() { updateBackground() }

    override func performAction() { onClick() }

    override func accessibilityPerformPress() -> Bool {
        onClick()
        return true
    }

    private func updateBackground() {
        let opacity: CGFloat = isOn ? 0.8 : (isHovered ? 0.1 : 0)
        layer?.backgroundColor = ThemeConstants.Colors.darkGray.withAlphaComponent(opacity).cgColor
    }
}
