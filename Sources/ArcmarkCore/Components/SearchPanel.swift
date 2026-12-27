import AppKit

/// The search window that opens over any app.
@MainActor
final class SearchPanelController {
    private let model: AppModel
    private let openLink: (URL, BrowserTarget?) -> Void
    private let openNote: (Note) -> Void
    private(set) var panel: NSPanel?

    init(model: AppModel, openLink: @escaping (URL, BrowserTarget?) -> Void, openNote: @escaping (Note) -> Void) {
        self.model = model
        self.openLink = openLink
        self.openNote = openNote
    }

    func toggle() {
        panel == nil ? show() : close()
    }

    func show() {
        close()
        let view = SearchPanelView(model: model) { [weak self] hit, workspace in
            self?.close()
            self?.open(hit, from: workspace)
        } onClose: { [weak self] in
            self?.close()
        }
        // The panel takes the keyboard without bringing Markway's other windows forward.
        let panel = KeyPanel(contentRect: NSRect(origin: .zero, size: SearchPanelView.size),
                             styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .modalPanel
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.contentView = view
        panel.onResignKey = { [weak self, weak panel] in
            // Only if it is still the one shown.
            if let panel, self?.panel === panel { self?.close() }
        }
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        if let area = screen?.visibleFrame {
            panel.setFrameTopLeftPoint(NSPoint(x: area.midX - SearchPanelView.size.width / 2,
                                               y: area.maxY - area.height * 0.16 + SearchPanelView.margin))
        }
        self.panel = panel
        panel.makeKeyAndOrderFront(nil)
        view.focus()
    }

    func close() {
        guard let old = panel else { return }
        panel = nil
        old.orderOut(nil)
    }

    private func open(_ hit: SearchHit, from workspace: Workspace) {
        switch hit.node {
        case .link(let link):
            if let url = URL(string: link.url) { openLink(url, BrowserManager.target(for: workspace)) }
        case .note(let note):
            openNote(note)
        case .folder:
            break
        }
    }
}

final class KeyPanel: NSPanel {
    var onResignKey: (() -> Void)?

    override var canBecomeKey: Bool { true }

    override func resignKey() {
        super.resignKey()
        onResignKey?()
    }
}

/// A field with results below it. ⌥Enter lists the workspaces to open the chosen bookmark with.
@MainActor
final class SearchPanelView: NSView, NSTextFieldDelegate {
    static let margin: CGFloat = 40
    private static let rowLimit = 8
    static let size = NSSize(width: 640 + margin * 2, height: 64 + 44 * CGFloat(rowLimit) + 60 + margin * 2)

    private enum Result {
        case hit(SearchHit)
        case workspace(Workspace)
    }

    private let model: AppModel
    private let onOpen: (SearchHit, Workspace) -> Void
    private let onClose: () -> Void
    private let card = NSView()
    private let field = NSTextField(string: "")
    private let rows = NSStackView()
    private let hint = NSTextField(labelWithString: "")
    private var results: [Result] = []
    private var highlighted = 0
    /// Set while a workspace is being chosen, with the text to go back to.
    private var choosing: (hit: SearchHit, text: String)?
    /// Looking up a profile's name reads the browser's files, so each is done once.
    private var browserNames: [UUID: String] = [:]

    init(model: AppModel, onOpen: @escaping (SearchHit, Workspace) -> Void, onClose: @escaping () -> Void) {
        self.model = model
        self.onOpen = onOpen
        self.onClose = onClose
        super.init(frame: NSRect(origin: .zero, size: Self.size))

        card.addFloatingShadow(opacity: 0.3, radius: 24, y: -10)
        card.layer?.backgroundColor = Palette.raised.cgColor
        card.layer?.cornerRadius = 16
        card.layer?.borderWidth = 1
        card.layer?.borderColor = Palette.hairline.cgColor
        let icon = NSImageView(image: NSImage(systemSymbolName: "magnifyingglass", accessibilityDescription: nil)!)
        icon.symbolConfiguration = .init(pointSize: 18, weight: .medium)
        icon.contentTintColor = Palette.secondaryText
        let divider = NSView()
        divider.wantsLayer = true
        divider.layer?.backgroundColor = Palette.hairline.cgColor
        field.font = .systemFont(ofSize: 20)
        field.textColor = Palette.ink
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.lineBreakMode = .byTruncatingTail
        field.cell?.isScrollable = true
        field.delegate = self
        rows.orientation = .vertical
        rows.alignment = .leading
        rows.spacing = 0
        hint.font = .systemFont(ofSize: 11)
        hint.textColor = Palette.secondaryText

        addSubview(card)
        card.translatesAutoresizingMaskIntoConstraints = false
        for view in [icon, field, divider, rows, hint] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            card.addSubview(view)
        }
        NSLayoutConstraint.activate([
            card.topAnchor.constraint(equalTo: topAnchor, constant: Self.margin),
            card.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Self.margin),
            card.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Self.margin),
            icon.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 20),
            icon.centerYAnchor.constraint(equalTo: field.centerYAnchor),
            field.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 12),
            field.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -20),
            field.topAnchor.constraint(equalTo: card.topAnchor, constant: 18),
            divider.topAnchor.constraint(equalTo: field.bottomAnchor, constant: 17),
            divider.leadingAnchor.constraint(equalTo: card.leadingAnchor),
            divider.trailingAnchor.constraint(equalTo: card.trailingAnchor),
            divider.heightAnchor.constraint(equalToConstant: 1),
            rows.topAnchor.constraint(equalTo: divider.bottomAnchor, constant: 8),
            rows.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 8),
            rows.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -8),
            hint.topAnchor.constraint(equalTo: rows.bottomAnchor, constant: 8),
            hint.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -18),
            hint.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -10)
        ])
        search()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func focus() {
        window?.makeFirstResponder(field)
    }

    // MARK: - Results

    private func search() {
        let placeholder: String
        if let choosing {
            results = QuickSwitch.matches(field.stringValue, in: model.workspaces).map(Result.workspace)
            placeholder = tr("用哪個工作區開啟「\(choosing.hit.title)」？", "Open “\(choosing.hit.title)” with which workspace?")
            hint.stringValue = tr("↩ 開啟　esc 返回", "↩ open　esc back")
        } else {
            results = GlobalSearch.hits(field.stringValue, in: model.selectableWorkspaces, currentId: model.activeWorkspace.id).map(Result.hit)
            placeholder = tr("搜尋所有書籤", "Search all bookmarks")
            hint.stringValue = tr("↩ 開啟　⌥↩ 選擇用哪個工作區開啟　esc 關閉", "↩ open　⌥↩ choose a workspace to open with　esc close")
        }
        field.placeholderAttributedString = NSAttributedString(string: placeholder, attributes: [
            .font: NSFont.systemFont(ofSize: 20), .foregroundColor: Palette.ink.withAlphaComponent(0.4)
        ])
        field.setAccessibilityLabel(placeholder)
        highlighted = 0
        showRows()
    }

    private func showRows() {
        rows.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for index in QuickSwitch.visibleRange(count: results.count, around: highlighted, limit: Self.rowLimit) {
            let row = SearchPanelRow(content(of: results[index]), isHighlighted: index == highlighted) { [weak self] in
                self?.choose(index, asksWorkspace: NSEvent.modifierFlags.contains(.option))
            }
            rows.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: rows.widthAnchor).isActive = true
        }
        if results.isEmpty {
            let label = NSTextField(labelWithString: "   " + (choosing != nil ? tr("找不到符合的工作區", "No matching workspaces")
                : field.stringValue.isEmpty ? tr("輸入關鍵字，或用 #標籤 搜尋", "Type to search, or use #tag") : tr("找不到符合的書籤", "No matching bookmarks")))
            label.textColor = Palette.secondaryText
            label.heightAnchor.constraint(equalToConstant: 32).isActive = true
            rows.addArrangedSubview(label)
        }
    }

    /// The workspace whose browser opens a hit: its own, or the active one for a shared bookmark.
    private func workspace(for hit: SearchHit) -> Workspace {
        model.workspaces.first { $0.id == hit.workspaceId } ?? model.activeWorkspace
    }

    private func browserName(_ workspace: Workspace) -> String {
        if let name = browserNames[workspace.id] { return name }
        let name = BrowserManager.target(for: workspace).map(BrowserManager.displayName) ?? tr("預設瀏覽器", "Default browser")
        browserNames[workspace.id] = name
        return name
    }

    private func content(of result: Result) -> SearchPanelRow.Content {
        switch result {
        case .workspace(let workspace):
            return .init(icon: nil, dot: workspace.colorId.color, title: workspace.name, subtitle: workspace.group ?? "",
                         detail: tr("用 \(browserName(workspace)) 開啟", "Opens in \(browserName(workspace))"))
        case .hit(let hit):
            guard case .link(let link) = hit.node else {
                return .init(icon: NodeIcon.image(for: hit.node), dot: nil, title: hit.title, subtitle: tr("筆記", "Note"), detail: hit.workspaceName)
            }
            let host = URL(string: link.url)?.host ?? ""
            return .init(icon: NodeIcon.image(for: hit.node), dot: nil, title: hit.title,
                         subtitle: host.hasPrefix("www.") ? String(host.dropFirst(4)) : host,
                         detail: tr("\(hit.workspaceName) · 用 \(browserName(workspace(for: hit))) 開啟", "\(hit.workspaceName) · opens in \(browserName(workspace(for: hit)))"))
        }
    }

    private func choose(_ index: Int, asksWorkspace: Bool) {
        guard results.indices.contains(index) else { return }
        switch results[index] {
        case .workspace(let workspace):
            if let choosing { onOpen(choosing.hit, workspace) }
        case .hit(let hit):
            // Notes always open in the default browser.
            if asksWorkspace, case .link = hit.node {
                choosing = (hit, field.stringValue)
                field.stringValue = ""
                search()
            } else {
                onOpen(hit, workspace(for: hit))
            }
        }
    }

    private func goBack() {
        guard let choosing else { return onClose() }
        self.choosing = nil
        field.stringValue = choosing.text
        search()
        field.currentEditor()?.moveToEndOfDocument(nil)
    }

    // MARK: - Keyboard

    func controlTextDidChange(_ obj: Notification) {
        search()
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.moveUp(_:)): move(-1)
        case #selector(NSResponder.moveDown(_:)): move(1)
        case #selector(NSResponder.insertNewline(_:)): choose(highlighted, asksWorkspace: false)
        case #selector(NSResponder.insertNewlineIgnoringFieldEditor(_:)): choose(highlighted, asksWorkspace: true)
        case #selector(NSResponder.cancelOperation(_:)): goBack()
        default: return false
        }
        return true
    }

    private func move(_ offset: Int) {
        guard !results.isEmpty else { return }
        highlighted = (highlighted + offset + results.count) % results.count
        showRows()
    }
}

private final class SearchPanelRow: BaseControl {
    struct Content {
        let icon: NSImage?
        let dot: NSColor?
        let title: String
        let subtitle: String
        let detail: String
    }

    private let isChosen: Bool
    private let onClick: () -> Void

    init(_ content: Content, isHighlighted: Bool, onClick: @escaping () -> Void) {
        isChosen = isHighlighted
        self.onClick = onClick
        super.init(frame: .zero)
        layer?.cornerRadius = 9

        let icon = NSImageView()
        icon.image = content.icon
        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.contentTintColor = Palette.secondaryText
        if let dot = content.dot {
            icon.wantsLayer = true
            icon.layer?.backgroundColor = dot.cgColor
            icon.layer?.cornerRadius = 5
        }
        func label(_ text: String, size: CGFloat, color: NSColor, priority: Float) -> NSTextField {
            let label = NSTextField(labelWithString: text)
            label.font = .systemFont(ofSize: size)
            label.textColor = color
            label.lineBreakMode = .byTruncatingTail
            label.setContentCompressionResistancePriority(.init(priority), for: .horizontal)
            return label
        }
        let title = label(content.title, size: 14, color: Palette.ink, priority: 260)
        let subtitle = label(content.subtitle, size: 12, color: Palette.secondaryText, priority: 250)
        let detail = label(content.detail, size: 12, color: Palette.secondaryText, priority: 270)
        detail.setContentHuggingPriority(.required, for: .horizontal)
        title.setContentHuggingPriority(.required, for: .horizontal)

        for view in [icon, title, subtitle, detail] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
            view.centerYAnchor.constraint(equalTo: centerYAnchor).isActive = true
        }
        let side: CGFloat = content.dot == nil ? 20 : 10
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 44),
            icon.centerXAnchor.constraint(equalTo: leadingAnchor, constant: 22),
            icon.widthAnchor.constraint(equalToConstant: side),
            icon.heightAnchor.constraint(equalToConstant: side),
            title.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 42),
            subtitle.leadingAnchor.constraint(equalTo: title.trailingAnchor, constant: 8),
            detail.leadingAnchor.constraint(greaterThanOrEqualTo: subtitle.trailingAnchor, constant: 12),
            detail.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            detail.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor, multiplier: 0.5)
        ])
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(tr("\(content.title)，\(content.detail)\(isHighlighted ? "，已選取" : "")", "\(content.title), \(content.detail)\(isHighlighted ? ", selected" : "")"))
        handleHoverStateChanged()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        super.hitTest(point) == nil ? nil : self
    }

    override func handleHoverStateChanged() {
        layer?.backgroundColor = (isChosen ? Palette.selection : isHovered ? Palette.hover : .clear).cgColor
    }

    override func performAction() { onClick() }

    override func accessibilityPerformPress() -> Bool {
        onClick()
        return true
    }
}

/// The icon of a bookmark, note or folder, from what is already on disk.
@MainActor
enum NodeIcon {
    static func image(for node: Node) -> NSImage? {
        switch node {
        case .link(let link):
            return link.customIcon.flatMap(image) ?? link.faviconPath.flatMap(NSImage.init(contentsOfFile:)) ?? symbol("globe")
        case .note(let note):
            return note.customIcon.flatMap(image) ?? symbol("doc.text.fill")
        case .folder(let folder):
            return folder.customIcon.flatMap(image) ?? symbol("folder.fill")
        }
    }

    private static func image(for icon: CustomIcon) -> NSImage? {
        switch icon {
        case .emoji(let emoji): return NodeListViewController.imageFromEmoji(emoji, size: 20)
        case .sfSymbol(let name): return symbol(name)
        case .cachedFavicon(let path): return NSImage(contentsOfFile: path)
        }
    }

    private static func symbol(_ name: String) -> NSImage? {
        let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(.init(pointSize: 14, weight: .medium))
        image?.isTemplate = true
        return image
    }
}
