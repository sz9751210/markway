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
    /// Whether a dragged bookmark (first id) can go to a workspace (second id).
    var canDropNode: ((UUID, UUID) -> Bool)?
    var onNodeDropped: ((UUID, UUID) -> Void)?
    var groupMenu: ((String) -> NSMenu)?
    var onTagToggled: ((String) -> Void)?
    var tagMenu: ((String) -> NSMenu)?
    /// Opens or closes the levels below a tag.
    var onTagExpanded: ((String) -> Void)?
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
    /// The collapsed group a bookmark is held over, and since when.
    private var heldGroup: (name: String, since: Date)?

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
        registerForDraggedTypes([nodePasteboardType])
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

        let add = NSButton(image: NSImage(systemSymbolName: "plus", accessibilityDescription: tr("新增工作區", "New Workspace"))!,
                           target: self, action: #selector(addWorkspace))
        add.isBordered = false
        add.contentTintColor = Palette.secondaryText
        add.toolTip = tr("新增工作區", "New Workspace")
        addHeader(tr("工作區", "Workspaces"), accessory: add)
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
                row.setAccessibilityLabel(tr("群組 \(group)，\(block.isCollapsed ? "已收合" : "已展開")", "Group \(group), \(block.isCollapsed ? "collapsed" : "expanded")"))
                addRow(row)
            }
            for workspace in block.rows {
                let row = SidebarRow(title: workspace.name, dot: workspace.colorId.color,
                                     indent: block.group == nil ? 0 : 16, isOn: workspace.id == new.selectedId)
                row.onClick = { [weak self] in self?.onWorkspaceSelected?(workspace.id) }
                row.onMenu = { [weak self] in self?.onWorkspaceMenu?(workspace.id, $0.locationInWindow) }
                row.onDrag = { [weak self] in self?.drag(.workspace(workspace.id), $0) }
                row.setAccessibilityLabel(tr("工作區 \(workspace.name)\(workspace.id == new.selectedId ? "，已選取" : "")", "Workspace \(workspace.name)\(workspace.id == new.selectedId ? ", selected" : "")"))
                workspaceRows[workspace.id] = row
                addRow(row)
            }
        }

        let isShared = new.selectedId == Workspace.sharedId
        let shared = SidebarRow(title: tr("共用", "Shared"), symbol: "square.on.square", isOn: isShared, count: new.sharedCount)
        shared.onClick = { [weak self] in self?.onWorkspaceSelected?(Workspace.sharedId) }
        shared.onMenu = { [weak self] in self?.onWorkspaceMenu?(Workspace.sharedId, $0.locationInWindow) }
        shared.toolTip = tr("管理每個工作區都看得到的書籤", "Manage the bookmarks listed in every workspace")
        shared.setAccessibilityLabel(tr("共用書籤，\(new.sharedCount) 個\(isShared ? "，已選取" : "")", "Shared bookmarks, \(new.sharedCount)\(isShared ? ", selected" : "")"))
        stack.arrangedSubviews.last.map { stack.setCustomSpacing(8, after: $0) }
        workspaceRows[Workspace.sharedId] = shared
        addRow(shared)

        if !new.tags.isEmpty {
            stack.setCustomSpacing(18, after: stack.arrangedSubviews.last!)
            addHeader(tr("標籤", "Tags"), accessory: nil)
            for tag in new.tags {
                let row = SidebarRow(title: tag.name, symbol: tag.hasChildren ? (tag.isExpanded ? "chevron.down" : "chevron.right")
                                        : tag.depth == 0 ? "number" : nil,
                                     indent: tag.depth == 0 ? 0 : CGFloat(tag.depth) * 16 + (tag.hasChildren ? -6 : 14),
                                     isOn: tag.state == .on, onColor: Palette.selection, count: tag.count)
                row.onClick = { [weak self] in self?.onTagToggled?(tag.tag) }
                if tag.hasChildren { row.onIconClick = { [weak self] in self?.onTagExpanded?(tag.tag) } }
                row.onMenu = { [weak self, weak row] event in
                    guard let self, let row, let menu = self.tagMenu?(tag.tag) else { return }
                    NSMenu.popUpContextMenu(menu, with: event, for: row)
                }
                row.toolTip = tag.depth > 0 ? "#\(tag.tag)" : nil
                row.setAccessibilityLabel(tr("標籤 \(tag.tag)，\(tag.count) 個連結\(tag.state == .on ? "，已選取" : "")", "Tag \(tag.tag), \(plural(tag.count, "link"))\(tag.state == .on ? ", selected" : "")"))
                addRow(row)
            }
        }

        settingsHolder.arrangedSubviews.forEach { $0.removeFromSuperview() }
        let settings = SidebarRow(title: tr("設定", "Settings"), symbol: "gearshape.fill", isOn: new.selectedId == nil)
        settings.onClick = { [weak self] in self?.onSettingsSelected?() }
        settings.setAccessibilityLabel(tr("設定", "Settings"))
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

    // MARK: - Bookmarks dragged from the list

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { draggingUpdated(sender) }

    // Also called regularly while the pointer rests, which keeps scrolling and opening groups going.
    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        scrollNearEdge(sender)
        openHeldGroup(sender)
        let target = nodeDrop(sender)?.workspaceId
        for (id, row) in workspaceRows { row.isDropTarget = id == target }
        return target == nil ? [] : .move
    }

    override func draggingExited(_ sender: NSDraggingInfo?) { endNodeDrag() }

    override func draggingEnded(_ sender: NSDraggingInfo) { endNodeDrag() }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let drop = nodeDrop(sender)
        endNodeDrag()
        guard let drop else { return false }
        onNodeDropped?(drop.nodeId, drop.workspaceId)
        return true
    }

    private func endNodeDrag() {
        heldGroup = nil
        workspaceRows.values.forEach { $0.isDropTarget = false }
    }

    private func isOver(_ row: SidebarRow, _ info: NSDraggingInfo) -> Bool {
        scrollView.frame.contains(convert(info.draggingLocation, from: nil))
            && row.bounds.contains(row.convert(info.draggingLocation, from: nil))
    }

    private func nodeDrop(_ info: NSDraggingInfo) -> (nodeId: UUID, workspaceId: UUID)? {
        guard let nodeId = info.draggingPasteboard.string(forType: nodePasteboardType).flatMap(UUID.init),
              let workspaceId = workspaceRows.first(where: { isOver($0.value, info) })?.key,
              canDropNode?(nodeId, workspaceId) == true else { return nil }
        return (nodeId, workspaceId)
    }

    private func openHeldGroup(_ info: NSDraggingInfo) {
        let collapsed = (content?.blocks ?? []).filter(\.isCollapsed).compactMap(\.group)
        guard let name = collapsed.first(where: { groupRows[$0].map { isOver($0, info) } ?? false }) else {
            heldGroup = nil
            return
        }
        if heldGroup?.name != name {
            heldGroup = (name, Date())
        } else if let since = heldGroup?.since, Date().timeIntervalSince(since) > 0.6 {
            // Never again for this stay, so it cannot flip back.
            heldGroup = (name, .distantFuture)
            onGroupToggled?(name)
        }
    }

    private func scrollNearEdge(_ info: NSDraggingInfo) {
        let y = scrollView.contentView.convert(info.draggingLocation, from: nil).y
        let visible = scrollView.contentView.bounds
        let edge: CGFloat = 24
        let step: CGFloat = y < visible.minY + edge ? -8 : y > visible.maxY - edge ? 8 : 0
        let top = min(max(0, visible.minY + step), max(0, stack.frame.height - visible.height))
        guard step != 0, top != visible.minY else { return }
        scrollView.contentView.scroll(to: NSPoint(x: visible.minX, y: top))
        scrollView.reflectScrolledClipView(scrollView.contentView)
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
    /// Clicks left of the title, if they do something else.
    var onIconClick: (() -> Void)?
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

    override func performAction() {
        if let onIconClick, let event = NSApp.currentEvent, event.window === window,
           convert(event.locationInWindow, from: nil).x < title.frame.minX - 2 {
            onIconClick()
        } else {
            onClick?()
        }
    }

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
