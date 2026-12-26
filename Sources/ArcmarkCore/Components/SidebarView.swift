import AppKit

/// What the sidebar shows, compared to avoid needless redraws.
struct SidebarContent: Equatable {
    struct WorkspaceRow: Equatable {
        let id: UUID
        let name: String
        let colorId: WorkspaceColorId
    }

    struct Block: Equatable {
        let group: String?
        let isCollapsed: Bool
        let rows: [WorkspaceRow]
        let total: Int
        /// First workspace of the block, even if it is hidden.
        let firstId: UUID
    }

    var blocks: [Block] = []
    var sharedCount = 0
    var tags: [TagBarItem] = []
    /// `nil` while Settings is shown.
    var selectedId: UUID?

    /// A collapsed group still shows the selected workspace, so the current one is always visible.
    static func blocks(for workspaces: [Workspace], collapsed: Set<String>, selectedId: UUID?) -> [Block] {
        WorkspaceGroups.blocks(workspaces).map { block in
            let isCollapsed = block.group.map(collapsed.contains) ?? false
            let shown = isCollapsed ? block.workspaces.filter { $0.id == selectedId } : block.workspaces
            return Block(group: block.group, isCollapsed: isCollapsed,
                         rows: shown.map { WorkspaceRow(id: $0.id, name: $0.name, colorId: $0.colorId) },
                         total: block.workspaces.count, firstId: block.workspaces[0].id)
        }
    }
}

/// The left column of a wide window: workspaces, then the tag tree, with Settings at the bottom.
@MainActor
final class SidebarView: NSView {
    static let width: CGFloat = 208

    var onWorkspaceSelected: ((UUID) -> Void)?
    var onWorkspaceMenu: ((UUID, NSPoint) -> Void)?
    var onWorkspaceRename: ((UUID, String) -> Void)?
    var onAddWorkspace: (() -> Void)?
    var onGroupToggled: ((String) -> Void)?
    var onDrop: ((SidebarDragItem, SidebarDrop) -> Void)?
    var groupMenu: ((String) -> NSMenu)?
    var onTagToggled: ((String) -> Void)?
    var onSettingsSelected: (() -> Void)?

    private let scrollView = OverlayScrollView()
    private let stack = TopAlignedStackView()
    private let settingsHolder = NSStackView()
    private var content: SidebarContent?
    private var workspaceRows: [UUID: SidebarRow] = [:]
    private var groupRows: [String: SidebarRow] = [:]
    private var drop: SidebarDrop?
    private var dragImage: NSImageView?
    private let dropLine = NSView()

    init() {
        super.init(frame: .zero)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 2
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        // Overlay scrollers do not take width from the rows.
        scrollView.scrollerStyle = .overlay
        scrollView.documentView = stack
        for view in [stack, scrollView, settingsHolder] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
        }
        addSubview(scrollView)
        addSubview(settingsHolder)
        NSLayoutConstraint.activate([
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: settingsHolder.topAnchor, constant: -8),
            settingsHolder.leadingAnchor.constraint(equalTo: leadingAnchor),
            settingsHolder.trailingAnchor.constraint(equalTo: trailingAnchor),
            settingsHolder.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: scrollView.contentView.leadingAnchor),
            stack.topAnchor.constraint(equalTo: scrollView.contentView.topAnchor),
            stack.widthAnchor.constraint(equalTo: scrollView.contentView.widthAnchor),
            widthAnchor.constraint(equalToConstant: Self.width)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(_ new: SidebarContent) {
        guard new != content else { return }
        let selectionChanged = new.selectedId != content?.selectedId
        content = new
        stack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        workspaceRows = [:]
        groupRows = [:]

        let add = NSButton(image: NSImage(systemSymbolName: "plus", accessibilityDescription: "新增工作區")!,
                           target: self, action: #selector(addWorkspace))
        add.isBordered = false
        add.contentTintColor = Palette.secondaryText
        add.toolTip = "新增工作區"
        addHeader("工作區", accessory: add)
        for block in new.blocks {
            if let group = block.group {
                let row = SidebarRow(title: group, symbol: block.isCollapsed ? "chevron.right" : "chevron.down",
                                     isGroup: true, count: block.isCollapsed ? block.total : nil)
                row.onClick = { [weak self] in self?.onGroupToggled?(group) }
                row.onMenu = { [weak self, weak row] event in
                    guard let row, let menu = self?.groupMenu?(group) else { return }
                    NSMenu.popUpContextMenu(menu, with: event, for: row)
                }
                row.onDrag = { [weak self] in self?.drag(.group(group), $0) }
                groupRows[group] = row
                row.setAccessibilityLabel("群組 \(group)，\(block.isCollapsed ? "已收合" : "已展開")")
                addRow(row)
            }
            for workspace in block.rows {
                let row = SidebarRow(title: workspace.name, dot: workspace.colorId.color,
                                     indent: block.group == nil ? 0 : 16, isOn: workspace.id == new.selectedId)
                row.onClick = { [weak self] in self?.onWorkspaceSelected?(workspace.id) }
                row.onMenu = { [weak self] in self?.onWorkspaceMenu?(workspace.id, $0.locationInWindow) }
                row.onDrag = { [weak self] in self?.drag(.workspace(workspace.id), $0) }
                row.setAccessibilityLabel("工作區 \(workspace.name)\(workspace.id == new.selectedId ? "，已選取" : "")")
                workspaceRows[workspace.id] = row
                addRow(row)
            }
        }

        let isShared = new.selectedId == Workspace.sharedId
        let shared = SidebarRow(title: "共用", symbol: "square.on.square", isOn: isShared, count: new.sharedCount)
        shared.onClick = { [weak self] in self?.onWorkspaceSelected?(Workspace.sharedId) }
        shared.onMenu = { [weak self] in self?.onWorkspaceMenu?(Workspace.sharedId, $0.locationInWindow) }
        shared.toolTip = "管理每個工作區都看得到的書籤"
        shared.setAccessibilityLabel("共用書籤，\(new.sharedCount) 個\(isShared ? "，已選取" : "")")
        stack.arrangedSubviews.last.map { stack.setCustomSpacing(8, after: $0) }
        addRow(shared)

        if !new.tags.isEmpty {
            stack.setCustomSpacing(18, after: stack.arrangedSubviews.last!)
            addHeader("標籤", accessory: nil)
            for tag in new.tags {
                let row = SidebarRow(title: tag.name, symbol: tag.depth == 0 ? "number" : nil,
                                     indent: tag.depth == 0 ? 0 : 14 + CGFloat(tag.depth) * 16,
                                     isOn: tag.state == .on, onColor: Palette.selection, count: tag.count)
                row.onClick = { [weak self] in self?.onTagToggled?(tag.tag) }
                row.toolTip = tag.depth > 0 ? "#\(tag.tag)" : nil
                row.setAccessibilityLabel("標籤 \(tag.tag)，\(tag.count) 個連結\(tag.state == .on ? "，已選取" : "")")
                addRow(row)
            }
        }

        settingsHolder.arrangedSubviews.forEach { $0.removeFromSuperview() }
        let settings = SidebarRow(title: "設定", symbol: "gearshape.fill", isOn: new.selectedId == nil)
        settings.onClick = { [weak self] in self?.onSettingsSelected?() }
        settings.setAccessibilityLabel("設定")
        settingsHolder.addArrangedSubview(settings)
        settings.widthAnchor.constraint(equalTo: settingsHolder.widthAnchor).isActive = true

        if selectionChanged, let id = new.selectedId, let row = workspaceRows[id] {
            layoutSubtreeIfNeeded()
            row.scrollToVisible(row.bounds)
        }
    }

    func beginInlineRename(workspaceId: UUID) {
        workspaceRows[workspaceId]?.beginRename { [weak self] name in self?.onWorkspaceRename?(workspaceId, name) }
    }

    // MARK: - Dragging

    private func drag(_ item: SidebarDragItem, _ phase: SidebarRow.DragPhase) {
        let row: SidebarRow?
        switch item {
        case .workspace(let id): row = workspaceRows[id]
        case .group(let name): row = groupRows[name]
        }
        switch phase {
        case .moved(let event):
            stack.autoscroll(with: event)
            if dragImage == nil, let row { beginDrag(row) }
            row?.alphaValue = 0.35
            let point = convert(event.locationInWindow, from: nil)
            if let dragImage, let host = dragImage.superview {
                // Beside the pointer, so the drop mark stays readable.
                let pointer = host.convert(event.locationInWindow, from: nil)
                dragImage.setFrameOrigin(NSPoint(x: pointer.x + 14, y: pointer.y - dragImage.frame.height / 2))
            }
            // Leaving the column means "put it back".
            show(bounds.contains(point) ? SidebarDrop.find(for: item, y: stack.convert(event.locationInWindow, from: nil).y,
                                                           in: blockFrames()) : nil)
        case .ended(let isCancelled):
            let target = drop
            show(nil)
            dragImage?.removeFromSuperview()
            dragImage = nil
            row?.alphaValue = 1
            if let target, !isCancelled { onDrop?(item, target) }
        }
    }

    private func beginDrag(_ row: SidebarRow) {
        let part = NSRect(x: 0, y: 0, width: min(row.bounds.width, 150), height: row.bounds.height)
        guard let host = window?.contentView, let picture = row.bitmapImageRepForCachingDisplay(in: part) else { return }
        row.cacheDisplay(in: part, to: picture)
        let image = NSImage(size: part.size)
        image.addRepresentation(picture)
        let view = NSImageView(image: image)
        view.frame = part
        view.wantsLayer = true
        view.layer?.backgroundColor = Palette.raised.cgColor
        view.layer?.cornerRadius = ThemeConstants.CornerRadius.small
        view.layer?.borderWidth = 1
        view.layer?.borderColor = Palette.hairline.cgColor
        view.alphaValue = 0.95
        host.addSubview(view)
        dragImage = view
    }

    private func blockFrames() -> [SidebarDrop.BlockFrame] {
        func extent(_ row: SidebarRow) -> ClosedRange<CGFloat> { row.frame.minY...row.frame.maxY }
        return (content?.blocks ?? []).map { block in
            SidebarDrop.BlockFrame(
                group: block.group, isCollapsed: block.isCollapsed, firstId: block.firstId,
                header: block.group.flatMap { groupRows[$0] }.map(extent),
                rows: block.rows.compactMap { row in workspaceRows[row.id].map { (row.id, extent($0)) } }
            )
        }
    }

    private func show(_ new: SidebarDrop?) {
        guard new != drop else { return }
        drop = new
        groupRows.values.forEach { $0.isDropTarget = false }
        dropLine.removeFromSuperview()
        switch new?.mark {
        case .group(let name):
            groupRows[name]?.isDropTarget = true
        case .line(let y, let isIndented):
            let x: CGFloat = isIndented ? 24 : 10
            dropLine.wantsLayer = true
            dropLine.layer?.backgroundColor = Palette.accent.cgColor
            dropLine.layer?.cornerRadius = 1.5
            dropLine.frame = NSRect(x: x, y: y - 1.5, width: stack.bounds.width - x - 10, height: 3)
            stack.addSubview(dropLine)
        case nil:
            break
        }
    }

    private func addRow(_ row: NSView) {
        stack.addArrangedSubview(row)
        row.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
    }

    private func addHeader(_ title: String, accessory: NSButton?) {
        let label = NSTextField(labelWithString: title)
        label.font = .systemFont(ofSize: 11, weight: .semibold)
        label.textColor = Palette.ink.withAlphaComponent(0.45)
        let header = NSView()
        for view in [label, accessory].compactMap({ $0 }) {
            view.translatesAutoresizingMaskIntoConstraints = false
            header.addSubview(view)
            view.centerYAnchor.constraint(equalTo: header.centerYAnchor).isActive = true
        }
        label.leadingAnchor.constraint(equalTo: header.leadingAnchor, constant: 10).isActive = true
        accessory?.trailingAnchor.constraint(equalTo: header.trailingAnchor, constant: -8).isActive = true
        header.heightAnchor.constraint(equalToConstant: 24).isActive = true
        addRow(header)
    }

    @objc private func addWorkspace() {
        onAddWorkspace?()
    }
}

private final class TopAlignedStackView: NSStackView {
    override var isFlipped: Bool { true }
}

private final class SidebarRow: BaseControl {
    var onClick: (() -> Void)?
    var onMenu: ((NSEvent) -> Void)?
    /// Rows without a handler cannot be dragged.
    var onDrag: ((DragPhase) -> Void)?
    var isDropTarget = false {
        didSet { updateBackground() }
    }

    enum DragPhase {
        case moved(NSEvent)
        case ended(isCancelled: Bool)
    }

    private let isOn: Bool
    private let onColor: NSColor
    private let title = InlineEditableTextField()

    init(title text: String, symbol: String? = nil, dot: NSColor? = nil, indent: CGFloat = 0,
         isGroup: Bool = false, isOn: Bool = false, onColor: NSColor = Palette.sidebarSelection, count: Int? = nil) {
        self.isOn = isOn
        self.onColor = onColor
        super.init(frame: .zero)
        layer?.cornerRadius = 7
        let color = Palette.ink.withAlphaComponent(isOn ? 1 : isGroup ? 0.6 : 0.82)

        let icon = NSView()
        if let dot {
            icon.wantsLayer = true
            icon.layer?.backgroundColor = dot.cgColor
            icon.layer?.cornerRadius = 5
        } else if let symbol {
            let image = NSImageView(image: NSImage(systemSymbolName: symbol, accessibilityDescription: nil) ?? NSImage())
            image.symbolConfiguration = .init(pointSize: isGroup ? 9 : 11, weight: .semibold)
            image.contentTintColor = color.withAlphaComponent(0.6)
            image.translatesAutoresizingMaskIntoConstraints = false
            icon.addSubview(image)
            NSLayoutConstraint.activate([
                image.centerXAnchor.constraint(equalTo: icon.centerXAnchor),
                image.centerYAnchor.constraint(equalTo: icon.centerYAnchor)
            ])
        }
        let hasIcon = dot != nil || symbol != nil
        let iconSize: CGFloat = dot == nil ? 12 : 10

        title.text = text
        title.font = .systemFont(ofSize: isGroup ? 12 : 13, weight: isGroup ? .semibold : isOn ? .medium : .regular)
        title.textColor = color
        title.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        title.textField.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let countLabel = NSTextField(labelWithString: count.map(String.init) ?? "")
        countLabel.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        countLabel.textColor = Palette.ink.withAlphaComponent(0.4)

        for view in [icon, title, countLabel] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 30),
            icon.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10 + indent + (12 - iconSize) / 2),
            icon.centerYAnchor.constraint(equalTo: centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: hasIcon ? iconSize : 0),
            icon.heightAnchor.constraint(equalToConstant: iconSize),
            title.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: hasIcon ? 8 + (12 - iconSize) / 2 : 0),
            title.centerYAnchor.constraint(equalTo: centerYAnchor),
            title.trailingAnchor.constraint(equalTo: countLabel.leadingAnchor, constant: -6),
            countLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            countLabel.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
        countLabel.setContentHuggingPriority(.required, for: .horizontal)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        updateBackground()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func beginRename(onCommit: @escaping (String) -> Void) {
        title.beginInlineRename(onCommit: onCommit, onCancel: {})
    }

    // The whole row is one target, except while its name is being edited.
    override func hitTest(_ point: NSPoint) -> NSView? {
        let hit = super.hitTest(point)
        return hit == nil || title.isEditing ? hit : self
    }

    override func handleHoverStateChanged() { updateBackground() }

    override func performAction() { onClick?() }

    override func mouseDown(with event: NSEvent) {
        guard let onDrag, let window else { return super.mouseDown(with: event) }
        let start = event.locationInWindow
        var lastDrag: NSEvent?
        var isCancelled = false
        // Periodic events keep the list scrolling while the pointer rests at its edge.
        defer { NSEvent.stopPeriodicEvents() }
        while let next = window.nextEvent(matching: [.leftMouseDragged, .leftMouseUp, .keyDown, .periodic]) {
            switch next.type {
            case .leftMouseDragged where !isCancelled:
                let point = next.locationInWindow
                if lastDrag == nil {
                    guard hypot(point.x - start.x, point.y - start.y) > 4 else { continue }
                    NSEvent.startPeriodicEvents(afterDelay: 0.1, withPeriod: 0.05)
                }
                lastDrag = next
                onDrag(.moved(next))
            case .periodic where !isCancelled:
                if let lastDrag { onDrag(.moved(lastDrag)) }
            case .keyDown where next.keyCode == 53 && lastDrag != nil && !isCancelled:
                isCancelled = true
                onDrag(.ended(isCancelled: true))
            case .leftMouseUp:
                if lastDrag == nil {
                    performAction()
                } else if !isCancelled {
                    onDrag(.ended(isCancelled: false))
                }
                refreshHoverState()
                return
            default:
                break
            }
        }
    }

    override func rightMouseDown(with event: NSEvent) { onMenu?(event) }

    override func accessibilityPerformPress() -> Bool {
        onClick?()
        return true
    }

    private func updateBackground() {
        let color = isDropTarget ? Palette.selection : isOn ? onColor : isHovered ? Palette.hover : .clear
        layer?.backgroundColor = color.cgColor
    }
}
