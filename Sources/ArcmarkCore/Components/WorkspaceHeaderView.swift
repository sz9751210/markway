import AppKit

/// The top of the content card in a wide window: the workspace, where its links open, and adding a link.
@MainActor
final class WorkspaceHeaderView: NSView {
    var onChooseBrowser: ((NSView) -> Void)?
    let addButton = PillButton(title: "貼上連結", symbol: "plus", isProminent: true)

    private let title = NSTextField(labelWithString: "")
    private let subtitle = NSTextField(labelWithString: "")
    private let browserButton = PillButton(title: "", symbol: nil, showsMenuArrow: true)

    init() {
        super.init(frame: .zero)
        title.font = .systemFont(ofSize: 21, weight: .bold)
        title.textColor = Palette.ink
        subtitle.font = .systemFont(ofSize: 12)
        subtitle.textColor = Palette.secondaryText
        for label in [title, subtitle] {
            label.lineBreakMode = .byTruncatingTail
            label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        }
        browserButton.toolTip = "這個工作區的連結用哪個瀏覽器開啟"
        browserButton.onClick = { [weak self] in
            guard let self else { return }
            self.onChooseBrowser?(self.browserButton)
        }
        addButton.toolTip = "把剪貼簿裡的網址加入書籤"

        let text = NSStackView(views: [title, subtitle])
        text.orientation = .vertical
        text.alignment = .leading
        text.spacing = 1
        for view in [text, browserButton, addButton] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            text.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4),
            text.topAnchor.constraint(equalTo: topAnchor),
            text.bottomAnchor.constraint(equalTo: bottomAnchor),
            text.trailingAnchor.constraint(lessThanOrEqualTo: browserButton.leadingAnchor, constant: -12),
            browserButton.trailingAnchor.constraint(equalTo: addButton.leadingAnchor, constant: -8),
            browserButton.centerYAnchor.constraint(equalTo: centerYAnchor),
            browserButton.widthAnchor.constraint(lessThanOrEqualToConstant: 220),
            addButton.trailingAnchor.constraint(equalTo: trailingAnchor),
            addButton.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(_ workspace: Workspace) {
        title.stringValue = workspace.name
        subtitle.stringValue = "\(BookmarkExporter.linkCount(in: [workspace])) 個書籤" + (workspace.id == Workspace.sharedId ? "，每個工作區都看得到" : "")
        let target = BrowserManager.target(for: workspace)
        browserButton.title = target.map(BrowserManager.displayName) ?? "預設瀏覽器"
        let app = target.flatMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0.bundleId) }
        browserButton.image = app.map { NSWorkspace.shared.icon(forFile: $0.path) }
        browserButton.setAccessibilityLabel("連結開啟方式：\(browserButton.title)")
    }
}

/// A small rounded button with an icon.
final class PillButton: BaseControl {
    var onClick: (() -> Void)?
    var title: String {
        get { label.stringValue }
        set { label.stringValue = newValue }
    }
    var image: NSImage? {
        get { icon.image }
        set {
            icon.image = newValue
            icon.isHidden = newValue == nil
        }
    }

    private let icon = NSImageView()
    private let label = NSTextField(labelWithString: "")
    private let isProminent: Bool

    override var isFlipped: Bool { true }

    init(title: String, symbol: String?, isProminent: Bool = false, showsMenuArrow: Bool = false) {
        self.isProminent = isProminent
        super.init(frame: .zero)
        let color = isProminent ? Palette.onInk : Palette.ink
        layer?.cornerRadius = 8
        label.stringValue = title
        label.font = .systemFont(ofSize: 12.5, weight: .medium)
        label.textColor = color
        label.lineBreakMode = .byTruncatingTail
        label.setContentCompressionResistancePriority(.init(400), for: .horizontal)
        icon.symbolConfiguration = .init(pointSize: 11, weight: .bold)
        icon.contentTintColor = color
        icon.imageScaling = .scaleProportionallyUpOrDown
        image = symbol.flatMap { NSImage(systemSymbolName: $0, accessibilityDescription: nil) }

        let content = NSStackView(views: [icon, label])
        content.spacing = 6
        if showsMenuArrow {
            let arrow = NSImageView(image: NSImage(systemSymbolName: "chevron.down", accessibilityDescription: nil)!)
            arrow.symbolConfiguration = .init(pointSize: 8, weight: .bold)
            arrow.contentTintColor = Palette.secondaryText
            content.addArrangedSubview(arrow)
        }
        content.translatesAutoresizingMaskIntoConstraints = false
        addSubview(content)
        let iconSize: CGFloat = symbol == nil ? 16 : 12
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 30),
            icon.widthAnchor.constraint(equalToConstant: iconSize),
            icon.heightAnchor.constraint(equalToConstant: iconSize),
            content.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 11),
            content.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -11),
            content.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(title)
        updateBackground()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        super.hitTest(point) == nil ? nil : self
    }

    override func handleHoverStateChanged() { updateBackground() }
    override func handlePressedStateChanged() { updateBackground() }
    override func performAction() { onClick?() }

    override func accessibilityPerformPress() -> Bool {
        onClick?()
        return true
    }

    private func updateBackground() {
        let color = isProminent
            ? Palette.ink.withAlphaComponent(isPressed ? 0.7 : isHovered ? 0.85 : 1)
            : Palette.ink.withAlphaComponent(isPressed ? 0.14 : isHovered ? 0.1 : 0.055)
        layer?.backgroundColor = color.cgColor
    }
}
