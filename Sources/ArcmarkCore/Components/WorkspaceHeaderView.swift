import AppKit

/// The top of the content card in a wide window: the workspace, where its links open, and adding a link.
@MainActor
final class WorkspaceHeaderView: NSView {
    var onChooseBrowser: ((NSView) -> Void)?
    /// Closes the open folders, or opens all if none is open.
    let foldersButton = PillButton(title: "", symbol: "arrow.down.and.line.horizontal.and.arrow.up")
    let layoutButton = PillButton(title: "", symbol: BookmarkLayout.list.symbol)
    let addButton = PillButton(title: tr("貼上連結", "Paste Link"), symbol: "plus", isProminent: true)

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
        browserButton.toolTip = tr("這個工作區的連結用哪個瀏覽器開啟", "The browser that opens this workspace's links")
        browserButton.onClick = { [weak self] in
            guard let self else { return }
            self.onChooseBrowser?(self.browserButton)
        }
        addButton.toolTip = tr("把剪貼簿裡的網址加入書籤", "Add the copied address as a bookmark")

        let text = NSStackView(views: [title, subtitle])
        text.orientation = .vertical
        text.alignment = .leading
        text.spacing = 1
        for view in [text, foldersButton, layoutButton, browserButton, addButton] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            text.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4),
            text.topAnchor.constraint(equalTo: topAnchor),
            text.bottomAnchor.constraint(equalTo: bottomAnchor),
            text.trailingAnchor.constraint(lessThanOrEqualTo: foldersButton.leadingAnchor, constant: -12),
            foldersButton.trailingAnchor.constraint(equalTo: layoutButton.leadingAnchor, constant: -8),
            foldersButton.centerYAnchor.constraint(equalTo: centerYAnchor),
            layoutButton.trailingAnchor.constraint(equalTo: browserButton.leadingAnchor, constant: -8),
            layoutButton.centerYAnchor.constraint(equalTo: centerYAnchor),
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

    func updateFolders(hasFolders: Bool, hasExpanded: Bool) {
        foldersButton.isHidden = !hasFolders
        let title = hasExpanded ? tr("全部收合資料夾", "Collapse all folders") : tr("全部展開資料夾", "Expand all folders")
        foldersButton.image = NSImage(systemSymbolName: hasExpanded ? "arrow.down.and.line.horizontal.and.arrow.up" : "arrow.up.and.line.horizontal.and.arrow.down",
                                      accessibilityDescription: nil)
        foldersButton.toolTip = title
        foldersButton.setAccessibilityLabel(title)
    }

    func update(_ workspace: Workspace) {
        title.stringValue = workspace.name
        subtitle.stringValue = tr("\(BookmarkExporter.linkCount(in: [workspace])) 個書籤", plural(BookmarkExporter.linkCount(in: [workspace]), "bookmark")) + (workspace.id == Workspace.sharedId ? tr("，每個工作區都看得到", ", listed in every workspace") : "")
        let layout = workspace.layout ?? .list
        layoutButton.image = NSImage(systemSymbolName: layout.symbol, accessibilityDescription: nil)
        layoutButton.toolTip = tr("顯示方式：\(layout.title)", "Layout: \(layout.title)")
        layoutButton.setAccessibilityLabel(layoutButton.toolTip)
        let target = BrowserManager.target(for: workspace)
        browserButton.title = target.map(BrowserManager.displayName) ?? tr("預設瀏覽器", "Default browser")
        let app = target.flatMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0.bundleId) }
        browserButton.image = app.map { NSWorkspace.shared.icon(forFile: $0.path) }
        browserButton.setAccessibilityLabel(tr("連結開啟方式：\(browserButton.title)", "Links open in \(browserButton.title)"))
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
        label.isHidden = title.isEmpty && symbol != nil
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
