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
    }

    var blocks: [Block] = []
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
                         total: block.workspaces.count)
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
    var groupMenu: ((String) -> NSMenu)?
    var onTagToggled: ((String) -> Void)?
    var onSettingsSelected: (() -> Void)?

    private let scrollView = NSScrollView()
    private let stack = TopAlignedStackView()
    private let settingsHolder = NSStackView()
    private var content: SidebarContent?
    private var workspaceRows: [UUID: SidebarRow] = [:]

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

        let add = NSButton(image: NSImage(systemSymbolName: "plus", accessibilityDescription: "新增工作區")!,
                           target: self, action: #selector(addWorkspace))
        add.isBordered = false
        add.contentTintColor = ThemeConstants.Colors.darkGray
        add.toolTip = "新增工作區"
        addHeader("工作區", accessory: add)
        for block in new.blocks {
            if let group = block.group {
                let row = SidebarRow(title: group, symbol: block.isCollapsed ? "chevron.right" : "chevron.down",
                                     weight: .semibold, count: block.isCollapsed ? block.total : nil)
                row.onClick = { [weak self] in self?.onGroupToggled?(group) }
                row.onMenu = { [weak self, weak row] event in
                    guard let row, let menu = self?.groupMenu?(group) else { return }
                    NSMenu.popUpContextMenu(menu, with: event, for: row)
                }
                row.setAccessibilityLabel("群組 \(group)，\(block.isCollapsed ? "已收合" : "已展開")")
                addRow(row)
            }
            for workspace in block.rows {
                let row = SidebarRow(title: workspace.name, dot: workspace.colorId.color,
                                     indent: block.group == nil ? 0 : 14, isOn: workspace.id == new.selectedId)
                row.onClick = { [weak self] in self?.onWorkspaceSelected?(workspace.id) }
                row.onMenu = { [weak self] in self?.onWorkspaceMenu?(workspace.id, $0.locationInWindow) }
                row.setAccessibilityLabel("工作區 \(workspace.name)\(workspace.id == new.selectedId ? "，已選取" : "")")
                workspaceRows[workspace.id] = row
                addRow(row)
            }
        }

        if !new.tags.isEmpty {
            stack.setCustomSpacing(16, after: stack.arrangedSubviews.last!)
            addHeader("標籤", accessory: nil)
            for tag in new.tags {
                let row = SidebarRow(title: (tag.depth == 0 ? "#" : "") + tag.name, indent: CGFloat(tag.depth) * 14,
                                     isOn: tag.state == .on, count: tag.count)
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

    private func addRow(_ row: NSView) {
        stack.addArrangedSubview(row)
        row.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
    }

    private func addHeader(_ title: String, accessory: NSButton?) {
        let label = NSTextField(labelWithString: title)
        label.font = .systemFont(ofSize: 11, weight: .semibold)
        label.textColor = ThemeConstants.Colors.darkGray.withAlphaComponent(0.6)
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

    private let isOn: Bool
    private let title = InlineEditableTextField()

    init(title text: String, symbol: String? = nil, dot: NSColor? = nil, indent: CGFloat = 0,
         weight: NSFont.Weight = .regular, isOn: Bool = false, count: Int? = nil) {
        self.isOn = isOn
        super.init(frame: .zero)
        layer?.cornerRadius = ThemeConstants.CornerRadius.small
        let color = isOn ? NSColor.white : ThemeConstants.Colors.darkGray

        let icon = NSView()
        if let dot {
            icon.wantsLayer = true
            icon.layer?.backgroundColor = dot.cgColor
            icon.layer?.cornerRadius = 6
            icon.layer?.borderWidth = 1.5
            icon.layer?.borderColor = (isOn ? NSColor.white : .black).withAlphaComponent(isOn ? 0.5 : 0.2).cgColor
        } else if let symbol {
            let image = NSImageView(image: NSImage(systemSymbolName: symbol, accessibilityDescription: nil) ?? NSImage())
            image.symbolConfiguration = .init(pointSize: 11, weight: .semibold)
            image.contentTintColor = color
            image.translatesAutoresizingMaskIntoConstraints = false
            icon.addSubview(image)
            NSLayoutConstraint.activate([
                image.centerXAnchor.constraint(equalTo: icon.centerXAnchor),
                image.centerYAnchor.constraint(equalTo: icon.centerYAnchor)
            ])
        }
        let hasIcon = dot != nil || symbol != nil

        title.text = text
        title.font = .systemFont(ofSize: 13, weight: weight)
        title.textColor = color
        title.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        title.textField.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let countLabel = NSTextField(labelWithString: count.map(String.init) ?? "")
        countLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        countLabel.textColor = color.withAlphaComponent(0.6)

        for view in [icon, title, countLabel] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 28),
            icon.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10 + indent),
            icon.centerYAnchor.constraint(equalTo: centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: hasIcon ? 12 : 0),
            icon.heightAnchor.constraint(equalToConstant: 12),
            title.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: hasIcon ? 8 : 0),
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

    override func rightMouseDown(with event: NSEvent) { onMenu?(event) }

    override func accessibilityPerformPress() -> Bool {
        onClick?()
        return true
    }

    private func updateBackground() {
        let opacity: CGFloat = isOn ? 0.85 : (isHovered ? 0.1 : 0)
        layer?.backgroundColor = ThemeConstants.Colors.darkGray.withAlphaComponent(opacity).cgColor
    }
}
