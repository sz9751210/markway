import AppKit

final class NodeRowView: BaseView {
    private let iconView = NSImageView()
    private let editableTitle = InlineEditableTextField()
    private let deleteButton = NSButton()
    private let iconTile = NSView()
    private let tagsView = RowTagsView()
    private let domainLabel = NSTextField(labelWithString: "")
    private let folderCount = NSTextField(labelWithString: "")
    private let disclosure = NSImageView()
    private var hasDomain = false
    private let clockBadgeContainer = NSView()
    private let clockBadgeHoverOverlay = NSView()
    private let clockIconView = NSImageView()
    private var isSelected = false
    private var showsDeleteButton = false
    private var isScheduled = false
    private var scheduleBadgeBackgroundColor: NSColor?
    private var metrics = ListMetrics()
    private var onDelete: (() -> Void)?
    private var tooltipURL: String?
    private var tooltipShowTask: DispatchWorkItem?
    private static let sharedTooltip = CustomTooltipView()
    private static weak var activeTooltipTask: DispatchWorkItem?
    static var isDragging = false
    private var iconLeadingConstraint: NSLayoutConstraint?
    private var iconWidthConstraint: NSLayoutConstraint?
    private var iconHeightConstraint: NSLayoutConstraint?
    private var titleTrailingToDeleteButton: NSLayoutConstraint!
    private var titleTrailingToEdge: NSLayoutConstraint!
    private var titleTrailingToTags: NSLayoutConstraint!
    private var iconTileSize: [NSLayoutConstraint] = []
    private var titleLeading: NSLayoutConstraint!
    /// Active for a row and for a tile in the grid, never together.
    private var rowConstraints: [NSLayoutConstraint] = []
    private var tileConstraints: [NSLayoutConstraint] = []
    /// The title of a tile, which can take two lines. `editableTitle` replaces it while renaming.
    private let tileTitle = NSTextField(wrappingLabelWithString: "")

    private static let scheduleBadgeSize: CGFloat = 14
    private static let scheduleBadgePadding: CGFloat = 1.5
    private static var scheduleBadgeIconSize: CGFloat { scheduleBadgeSize - scheduleBadgePadding * 2 }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setupViews()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupViews()
    }

    private func setupViews() {
        layer?.cornerRadius = metrics.rowCornerRadius
        layer?.masksToBounds = true

        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconView.imageScaling = .scaleProportionallyDown
        iconView.wantsLayer = true
        iconView.layer?.cornerRadius = metrics.iconCornerRadius
        iconView.layer?.masksToBounds = true

        editableTitle.translatesAutoresizingMaskIntoConstraints = false

        deleteButton.translatesAutoresizingMaskIntoConstraints = false
        deleteButton.bezelStyle = .texturedRounded
        deleteButton.isBordered = false
        let deleteIconConfig = NSImage.SymbolConfiguration(pointSize: 11, weight: .semibold)
        deleteButton.image = NSImage(systemSymbolName: "xmark", accessibilityDescription: nil)?
            .withSymbolConfiguration(deleteIconConfig)
        deleteButton.target = self
        deleteButton.action = #selector(handleDelete)
        deleteButton.setButtonType(.momentaryChange)

        clockBadgeContainer.translatesAutoresizingMaskIntoConstraints = false
        clockBadgeContainer.wantsLayer = true
        clockBadgeContainer.isHidden = true
        clockBadgeContainer.layer?.cornerRadius = Self.scheduleBadgeSize / 2
        clockBadgeContainer.layer?.masksToBounds = true

        clockBadgeHoverOverlay.translatesAutoresizingMaskIntoConstraints = false
        clockBadgeHoverOverlay.wantsLayer = true
        clockBadgeHoverOverlay.isHidden = true

        clockIconView.translatesAutoresizingMaskIntoConstraints = false
        clockIconView.imageScaling = .scaleProportionallyDown

        iconTile.translatesAutoresizingMaskIntoConstraints = false
        iconTile.wantsLayer = true
        iconTile.layer?.cornerRadius = 7
        addSubview(iconTile)
        addSubview(iconView)
        addSubview(editableTitle)
        addSubview(deleteButton)
        tileTitle.translatesAutoresizingMaskIntoConstraints = false
        tileTitle.isSelectable = false
        tileTitle.alignment = .center
        tileTitle.maximumNumberOfLines = 2
        tileTitle.cell?.truncatesLastVisibleLine = true
        tileTitle.isHidden = true
        addSubview(tileTitle)

        tagsView.isHidden = true
        tagsView.setContentHuggingPriority(.required, for: .horizontal)
        // A long title truncates before the tags do; the tags' own width is capped below.
        tagsView.setContentCompressionResistancePriority(.init(800), for: .horizontal)
        domainLabel.font = .systemFont(ofSize: 12)
        domainLabel.textColor = Palette.ink.withAlphaComponent(0.4)
        domainLabel.lineBreakMode = .byTruncatingTail
        // The title takes the space first.
        domainLabel.setContentCompressionResistancePriority(.init(100), for: .horizontal)
        folderCount.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        folderCount.textColor = Palette.ink.withAlphaComponent(0.4)
        disclosure.symbolConfiguration = .init(pointSize: 10, weight: .semibold)
        disclosure.contentTintColor = Palette.ink.withAlphaComponent(0.4)
        for view in [tagsView, domainLabel, folderCount, disclosure] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        addSubview(clockBadgeContainer)
        clockBadgeContainer.addSubview(clockBadgeHoverOverlay)
        clockBadgeContainer.addSubview(clockIconView)

        iconLeadingConstraint = iconView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16)
        iconWidthConstraint = iconView.widthAnchor.constraint(equalToConstant: 26)
        iconHeightConstraint = iconView.heightAnchor.constraint(equalToConstant: 26)

        titleTrailingToDeleteButton = editableTitle.trailingAnchor.constraint(
            lessThanOrEqualTo: deleteButton.leadingAnchor, constant: -14)
        titleTrailingToEdge = editableTitle.trailingAnchor.constraint(
            lessThanOrEqualTo: trailingAnchor, constant: -16)

        titleTrailingToTags = editableTitle.trailingAnchor.constraint(
            lessThanOrEqualTo: tagsView.leadingAnchor, constant: -8)

        iconTileSize = [iconTile.widthAnchor.constraint(equalToConstant: 28), iconTile.heightAnchor.constraint(equalToConstant: 28)]
        titleLeading = editableTitle.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 15)
        rowConstraints = [
            iconLeadingConstraint!,
            iconView.centerYAnchor.constraint(equalTo: centerYAnchor),
            titleLeading,
            editableTitle.centerYAnchor.constraint(equalTo: centerYAnchor),
            deleteButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            deleteButton.centerYAnchor.constraint(equalTo: centerYAnchor),
            domainLabel.leadingAnchor.constraint(equalTo: editableTitle.trailingAnchor, constant: 8),
            domainLabel.trailingAnchor.constraint(lessThanOrEqualTo: tagsView.leadingAnchor, constant: -8),
            domainLabel.trailingAnchor.constraint(lessThanOrEqualTo: deleteButton.leadingAnchor, constant: -8),
            domainLabel.firstBaselineAnchor.constraint(equalTo: editableTitle.textField.firstBaselineAnchor)
        ]
        tileConstraints = [
            iconView.centerXAnchor.constraint(equalTo: centerXAnchor),
            iconView.centerYAnchor.constraint(equalTo: topAnchor, constant: 34),
            tileTitle.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 6),
            tileTitle.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6),
            tileTitle.topAnchor.constraint(equalTo: topAnchor, constant: 64),
            editableTitle.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 6),
            editableTitle.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6),
            editableTitle.topAnchor.constraint(equalTo: topAnchor, constant: 64),
            deleteButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -2),
            deleteButton.topAnchor.constraint(equalTo: topAnchor, constant: 2)
        ]
        NSLayoutConstraint.activate(iconTileSize + rowConstraints + [titleTrailingToEdge])
        NSLayoutConstraint.activate([
            tagsView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            tagsView.centerYAnchor.constraint(equalTo: centerYAnchor),
            tagsView.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor, multiplier: 0.4),
            iconTile.centerXAnchor.constraint(equalTo: iconView.centerXAnchor),
            iconTile.centerYAnchor.constraint(equalTo: iconView.centerYAnchor),
            disclosure.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
            disclosure.centerYAnchor.constraint(equalTo: centerYAnchor),
            disclosure.widthAnchor.constraint(equalToConstant: 12),
            folderCount.trailingAnchor.constraint(equalTo: disclosure.leadingAnchor, constant: -6),
            folderCount.centerYAnchor.constraint(equalTo: centerYAnchor),

            iconWidthConstraint!,
            iconHeightConstraint!,

            deleteButton.widthAnchor.constraint(equalToConstant: 22),
            deleteButton.heightAnchor.constraint(equalToConstant: 22),

            clockBadgeContainer.centerXAnchor.constraint(equalTo: iconView.trailingAnchor),
            clockBadgeContainer.centerYAnchor.constraint(equalTo: iconView.bottomAnchor),
            clockBadgeContainer.widthAnchor.constraint(equalToConstant: Self.scheduleBadgeSize),
            clockBadgeContainer.heightAnchor.constraint(equalToConstant: Self.scheduleBadgeSize),

            clockBadgeHoverOverlay.leadingAnchor.constraint(equalTo: clockBadgeContainer.leadingAnchor),
            clockBadgeHoverOverlay.trailingAnchor.constraint(equalTo: clockBadgeContainer.trailingAnchor),
            clockBadgeHoverOverlay.topAnchor.constraint(equalTo: clockBadgeContainer.topAnchor),
            clockBadgeHoverOverlay.bottomAnchor.constraint(equalTo: clockBadgeContainer.bottomAnchor),

            clockIconView.centerXAnchor.constraint(equalTo: clockBadgeContainer.centerXAnchor),
            clockIconView.centerYAnchor.constraint(equalTo: clockBadgeContainer.centerYAnchor),
            clockIconView.widthAnchor.constraint(equalToConstant: Self.scheduleBadgeIconSize),
            clockIconView.heightAnchor.constraint(equalToConstant: Self.scheduleBadgeIconSize)
        ])

    }

    func configure(title: String,
                   icon: NSImage?,
                   titleFont: NSFont,
                   showDelete: Bool,
                   metrics: ListMetrics,
                   onDelete: (() -> Void)?,
                   isSelected: Bool,
                   isScheduled: Bool = false,
                   scheduleBadgeBackgroundColor: NSColor? = nil,
                   tooltipURL: String? = nil,
                   tags: [String] = [],
                   details: String = "",
                   folder: (count: Int, isExpanded: Bool)? = nil) {
        tooltipShowTask?.cancel()
        tooltipShowTask = nil
        self.tooltipURL = tooltipURL.map { details.isEmpty ? $0 : $0 + "\n" + details }
        self.metrics = metrics
        setTile(metrics.isTile)
        self.isSelected = isSelected
        self.isScheduled = isScheduled
        self.scheduleBadgeBackgroundColor = scheduleBadgeBackgroundColor
        tagsView.tags = RowDetail.tags.isShown ? tags : []
        let host = tooltipURL.flatMap { URL(string: $0)?.host } ?? ""
        let shown = [RowDetail.address.isShown ? (host.hasPrefix("www.") ? String(host.dropFirst(4)) : host) : "",
                     RowDetail.details.isShown ? details : ""]
        domainLabel.stringValue = shown.filter { !$0.isEmpty }.joined(separator: " · ")
        hasDomain = !domainLabel.stringValue.isEmpty
        setFolder(folder)
        configureClockBadge()
        updateVisualState()
        if editableTitle.isEditing {
            if editableTitle.text != title {
                cancelInlineRename()
                editableTitle.text = title
            }
        } else {
            editableTitle.text = title
        }
        editableTitle.font = titleFont
        editableTitle.textColor = metrics.titleColor
        tileTitle.stringValue = title
        tileTitle.font = titleFont
        tileTitle.textColor = metrics.titleColor
        updateTileTitle()
        // The address tooltip, which also has the description, takes its place when that is on.
        let tip = [metrics.isTile ? title : "", details].filter { !$0.isEmpty }.joined(separator: "\n")
        toolTip = tip.isEmpty || UserDefaults.standard.bool(forKey: UserDefaultsKeys.tooltipsEnabled) ? nil : tip

        iconView.image = icon
        if let icon {
            iconView.contentTintColor = !icon.isTemplate ? nil : folder != nil ? Palette.accent : metrics.iconTintColor
        }
        iconTile.isHidden = folder != nil
        // Many site icons are black, so in dark mode they sit on a light tile.
        let needsLightTile = Palette.isDark && icon?.isTemplate == false
        iconTile.layer?.backgroundColor = (needsLightTile ? Palette.rgb(0xE6E6EA) : Palette.fill).cgColor

        layer?.cornerRadius = metrics.rowCornerRadius
        iconView.layer?.cornerRadius = metrics.iconCornerRadius
        deleteButton.contentTintColor = metrics.deleteTintColor
        iconWidthConstraint?.constant = metrics.iconSize
        iconHeightConstraint?.constant = metrics.iconSize
        iconTileSize.forEach { $0.constant = metrics.iconTileSize }
        iconTile.layer?.cornerRadius = metrics.iconTileSize / 4
        titleLeading.constant = metrics.titleGap

        showsDeleteButton = showDelete
        self.onDelete = onDelete

        refreshHoverState()
    }

    /// Shows how many items a folder has and whether it is open. `nil` for other rows.
    func setFolder(_ folder: (count: Int, isExpanded: Bool)?) {
        folderCount.isHidden = folder == nil
        disclosure.isHidden = folder == nil
        guard let folder else { return }
        folderCount.stringValue = "\(folder.count)"
        disclosure.image = NSImage(systemSymbolName: folder.isExpanded ? "chevron.down" : "chevron.right",
                                   accessibilityDescription: folder.isExpanded ? tr("已展開", "Expanded") : tr("已收合", "Collapsed"))
    }

    private func setTile(_ isTile: Bool) {
        guard isTile != tileConstraints[0].isActive else { return }
        if isTile {
            NSLayoutConstraint.deactivate(rowConstraints + [titleTrailingToDeleteButton, titleTrailingToEdge, titleTrailingToTags])
            NSLayoutConstraint.activate(tileConstraints)
        } else {
            NSLayoutConstraint.deactivate(tileConstraints)
            NSLayoutConstraint.activate(rowConstraints)
        }
        editableTitle.textField.alignment = isTile ? .center : .natural
        iconView.imageScaling = isTile ? .scaleProportionallyUpOrDown : .scaleProportionallyDown
    }

    private func updateTileTitle() {
        tileTitle.isHidden = !metrics.isTile || editableTitle.isEditing
        editableTitle.isHidden = metrics.isTile && !editableTitle.isEditing
    }

    override func layout() {
        super.layout()
        updateDomainVisibility()
    }

    private func updateDomainVisibility() {
        let hidden = !hasDomain || editableTitle.isEditing || bounds.width < 460
        if domainLabel.isHidden != hidden { domainLabel.isHidden = hidden }
    }

    func setIndentation(depth: Int, metrics: ListMetrics) {
        iconLeadingConstraint?.constant = metrics.leftPadding + CGFloat(depth) * metrics.indentWidth
    }

    var isInlineRenaming: Bool {
        editableTitle.isEditing
    }

    func beginInlineRename(onCommit: @escaping (String) -> Void, onCancel: @escaping () -> Void) {
        editableTitle.beginInlineRename(onCommit: { [weak self] name in
            self?.tileTitle.stringValue = name
            self?.updateTileTitle()
            onCommit(name)
        }, onCancel: { [weak self] in
            self?.updateTileTitle()
            onCancel()
        })
        updateTileTitle()
        updateDomainVisibility()
    }

    func cancelInlineRename() {
        editableTitle.cancelInlineRename()
    }

    static func hideSharedTooltip() {
        activeTooltipTask?.cancel()
        activeTooltipTask = nil
        sharedTooltip.hide()
    }

    @objc private func handleDelete() {
        onDelete?()
    }

    override func handleHoverStateChanged() {
        updateVisualState()

        tooltipShowTask?.cancel()
        tooltipShowTask = nil

        if isHovered, !NodeRowView.isDragging,
           let url = tooltipURL, !url.isEmpty,
           UserDefaults.standard.bool(forKey: UserDefaultsKeys.tooltipsEnabled) {
            let task = DispatchWorkItem { [weak self] in
                guard let self, self.isHovered, let parentWindow = self.window else { return }
                NodeRowView.sharedTooltip.show(text: url, cursorPosition: NSEvent.mouseLocation, parentWindow: parentWindow)
            }
            tooltipShowTask = task
            NodeRowView.activeTooltipTask = task
            DispatchQueue.main.asyncAfter(deadline: .now() + TooltipConstants.showDelay, execute: task)
        } else {
            NodeRowView.sharedTooltip.hide()
        }
    }

    private func updateVisualState() {
        let showDelete: Bool
        let showBadgeHoverOverlay: Bool
        if isSelected {
            layer?.backgroundColor = metrics.selectedBackgroundColor.cgColor
            showDelete = false
            showBadgeHoverOverlay = false
        } else if isHovered {
            layer?.backgroundColor = metrics.hoverBackgroundColor.cgColor
            showDelete = showsDeleteButton
            showBadgeHoverOverlay = true
        } else {
            layer?.backgroundColor = NSColor.clear.cgColor
            showDelete = false
            showBadgeHoverOverlay = false
        }

        deleteButton.isHidden = !showDelete
        clockBadgeContainer.isHidden = !isScheduled
        clockBadgeHoverOverlay.isHidden = !showBadgeHoverOverlay
        clockBadgeHoverOverlay.layer?.backgroundColor = metrics.hoverBackgroundColor.cgColor

        let showTags = !metrics.isTile && !showDelete && !tagsView.tags.isEmpty
        tagsView.isHidden = !showTags
        updateDomainVisibility()
        if metrics.isTile { return }
        // Deactivate before activating so no two of these are ever active together.
        NSLayoutConstraint.deactivate([titleTrailingToDeleteButton, titleTrailingToEdge, titleTrailingToTags])
        if showDelete {
            titleTrailingToDeleteButton.isActive = true
        } else if showTags {
            titleTrailingToTags.isActive = true
        } else {
            titleTrailingToEdge.isActive = true
        }
    }

    private func configureClockBadge() {
        guard isScheduled else { return }
        let config = NSImage.SymbolConfiguration(pointSize: Self.scheduleBadgeIconSize, weight: .bold)
        clockIconView.image = NSImage(systemSymbolName: "clock.fill", accessibilityDescription: tr("已排程", "Scheduled"))?
            .withSymbolConfiguration(config)
        clockIconView.contentTintColor = ThemeConstants.Colors.darkGray
            .withAlphaComponent(ThemeConstants.Opacity.high)
        clockBadgeContainer.layer?.backgroundColor = (scheduleBadgeBackgroundColor ?? .clear).cgColor
    }
}
