import AppKit

/// A horizontally scrolling row of tags. Clicking one filters the list by it and shows the level below.
@MainActor
final class TagBarView: NSView {
    static let height: CGFloat = 24

    var onToggle: ((String) -> Void)?

    private let scrollView = OverlayScrollView()
    private let stack = NSStackView()
    private var shown: [TagBarItem] = []

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        stack.orientation = .horizontal
        stack.spacing = 6
        stack.translatesAutoresizingMaskIntoConstraints = false

        scrollView.drawsBackground = false
        scrollView.hasHorizontalScroller = false
        scrollView.hasVerticalScroller = false
        scrollView.horizontalScrollElasticity = .allowed
        scrollView.verticalScrollElasticity = .none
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
            stack.heightAnchor.constraint(equalToConstant: Self.height),
            heightAnchor.constraint(equalToConstant: Self.height)
        ])
        isHidden = true
    }

    func update(_ items: [TagBarItem]) {
        guard items != shown else { return }
        shown = items
        stack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for item in items {
            let chip = TagChipButton(item: item)
            chip.target = self
            chip.action = #selector(chipClicked(_:))
            stack.addArrangedSubview(chip)
        }
    }

    @objc private func chipClicked(_ sender: TagChipButton) {
        onToggle?(sender.tagName)
    }
}

private final class TagChipButton: NSButton {
    let tagName: String

    init(item: TagBarItem) {
        tagName = item.tag
        super.init(frame: .zero)
        let isOn = item.state == .on
        isBordered = false
        wantsLayer = true
        layer?.cornerRadius = 12
        let background = isOn ? Palette.selection : item.state == .open ? Palette.ink.withAlphaComponent(0.12) : Palette.fill
        layer?.backgroundColor = background.cgColor
        let prefix = item.depth == 0 ? "#" : String(repeating: "›", count: item.depth) + " "
        // The arrow says there are more levels to open.
        let suffix = item.hasChildren && item.state == .off ? " ›" : ""
        attributedTitle = NSAttributedString(string: "\(prefix)\(item.name)  \(item.count)\(suffix)", attributes: [
            .font: NSFont.systemFont(ofSize: 12, weight: .medium),
            .foregroundColor: isOn ? Palette.ink : Palette.ink.withAlphaComponent(0.75)
        ])
        toolTip = item.depth > 0 ? "#\(item.tag)" : nil
        setAccessibilityLabel(tr("標籤 \(item.tag)，\(item.count) 個連結\(isOn ? "，已選取" : "")", "Tag \(item.tag), \(plural(item.count, "link"))\(isOn ? ", selected" : "")"))
        heightAnchor.constraint(equalToConstant: TagBarView.height).isActive = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var intrinsicContentSize: NSSize {
        NSSize(width: super.intrinsicContentSize.width + 16, height: TagBarView.height)
    }
}
