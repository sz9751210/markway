import AppKit

enum QuickSwitch {
    /// Workspaces whose name or group contains every typed word, best match first.
    static func matches(_ text: String, in workspaces: [Workspace]) -> [Workspace] {
        let words = text.split(whereSeparator: \.isWhitespace).map(String.init)
        guard !words.isEmpty else { return workspaces }
        func contains(_ text: String, _ word: String) -> Bool { text.localizedStandardContains(word) }
        func rank(_ workspace: Workspace) -> Int? {
            guard words.allSatisfy({ contains(workspace.name, $0) || contains(workspace.group ?? "", $0) }) else { return nil }
            if workspace.name.lowercased().hasPrefix(words[0].lowercased()) { return 0 }
            return words.contains { contains(workspace.name, $0) } ? 1 : 2
        }
        let ranked = workspaces.enumerated().compactMap { index, workspace in
            rank(workspace).map { (rank: $0, index: index, workspace: workspace) }
        }
        return ranked.sorted { ($0.rank, $0.index) < ($1.rank, $1.index) }.map(\.workspace)
    }

    /// The part of a list of `count` rows to show so that `index` is visible.
    static func visibleRange(count: Int, around index: Int, limit: Int) -> Range<Int> {
        let start = max(0, min(index - limit / 2, count - limit))
        return start..<min(count, start + limit)
    }
}

/// Covers the window with a field for jumping to a workspace by name.
@MainActor
final class QuickSwitchView: NSView, NSTextFieldDelegate {
    private static let rowLimit = 9

    private let workspaces: [Workspace]
    private let onChoose: (UUID) -> Void
    private let onClose: () -> Void
    private let field = NSTextField(string: "")
    private let rows = NSStackView()
    private let card = NSView()
    private var results: [Workspace]
    private var highlighted: Int

    init(workspaces: [Workspace], currentId: UUID?, onChoose: @escaping (UUID) -> Void, onClose: @escaping () -> Void) {
        self.workspaces = workspaces
        self.onChoose = onChoose
        self.onClose = onClose
        results = workspaces
        highlighted = workspaces.firstIndex { $0.id == currentId } ?? 0
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.withAlphaComponent(Palette.isDark ? 0.4 : 0.18).cgColor

        card.addFloatingShadow(opacity: 0.25, radius: 30, y: -12)
        card.layer?.backgroundColor = Palette.raised.cgColor
        card.layer?.cornerRadius = 14
        card.layer?.borderWidth = 1
        card.layer?.borderColor = Palette.hairline.cgColor
        let icon = NSImageView(image: NSImage(systemSymbolName: "magnifyingglass", accessibilityDescription: nil)!)
        icon.symbolConfiguration = .init(pointSize: 15, weight: .medium)
        icon.contentTintColor = Palette.secondaryText
        let divider = NSView()
        divider.wantsLayer = true
        divider.layer?.backgroundColor = Palette.hairline.cgColor
        field.placeholderAttributedString = NSAttributedString(string: tr("輸入工作區或群組名稱", "Workspace or group name"), attributes: [
            .font: NSFont.systemFont(ofSize: 16), .foregroundColor: Palette.ink.withAlphaComponent(0.5)
        ])
        field.font = .systemFont(ofSize: 16)
        field.textColor = Palette.ink
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.delegate = self
        field.setAccessibilityLabel(tr("快速切換工作區", "Switch workspace"))
        rows.orientation = .vertical
        rows.alignment = .leading
        rows.spacing = 2

        addSubview(card)
        card.addSubview(field)
        card.addSubview(rows)
        card.addSubview(icon)
        card.addSubview(divider)
        for view in [card, field, rows, icon, divider] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
        }
        let width = card.widthAnchor.constraint(equalToConstant: 440)
        width.priority = .init(400)
        NSLayoutConstraint.activate([
            width,
            card.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor, constant: -24),
            card.centerXAnchor.constraint(equalTo: centerXAnchor),
            card.topAnchor.constraint(equalTo: topAnchor, constant: 84),
            icon.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 18),
            icon.centerYAnchor.constraint(equalTo: field.centerYAnchor),
            divider.leadingAnchor.constraint(equalTo: card.leadingAnchor),
            divider.trailingAnchor.constraint(equalTo: card.trailingAnchor),
            divider.topAnchor.constraint(equalTo: field.bottomAnchor, constant: 14),
            divider.heightAnchor.constraint(equalToConstant: 1),
            field.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 10),
            field.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -16),
            field.topAnchor.constraint(equalTo: card.topAnchor, constant: 15),
            rows.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 8),
            rows.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -8),
            rows.topAnchor.constraint(equalTo: divider.bottomAnchor, constant: 8),
            rows.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -8)
        ])
        showRows()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func focus() {
        window?.makeFirstResponder(field)
    }

    // MARK: - Keyboard

    func controlTextDidChange(_ obj: Notification) {
        results = QuickSwitch.matches(field.stringValue, in: workspaces)
        highlighted = 0
        showRows()
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.moveUp(_:)): move(-1)
        case #selector(NSResponder.moveDown(_:)): move(1)
        case #selector(NSResponder.insertNewline(_:)):
            if results.indices.contains(highlighted) { onChoose(results[highlighted].id) }
        case #selector(NSResponder.cancelOperation(_:)): onClose()
        default: return false
        }
        return true
    }

    private func move(_ offset: Int) {
        guard !results.isEmpty else { return }
        highlighted = (highlighted + offset + results.count) % results.count
        showRows()
    }

    private func showRows() {
        rows.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for index in QuickSwitch.visibleRange(count: results.count, around: highlighted, limit: Self.rowLimit) {
            let workspace = results[index]
            let number = workspaces.firstIndex { $0.id == workspace.id }.flatMap { $0 < 9 && workspace.id != Workspace.sharedId ? $0 + 1 : nil }
            let row = QuickSwitchRow(workspace, number: number, isHighlighted: index == highlighted) { [weak self] in
                self?.onChoose(workspace.id)
            }
            rows.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: rows.widthAnchor).isActive = true
        }
        if results.isEmpty {
            let label = NSTextField(labelWithString: tr("  找不到符合的工作區", "  No matching workspaces"))
            label.textColor = Palette.ink.withAlphaComponent(0.6)
            label.heightAnchor.constraint(equalToConstant: 26).isActive = true
            rows.addArrangedSubview(label)
        }
    }

    // MARK: - Mouse

    override var mouseDownCanMoveWindow: Bool { false }

    override func mouseDown(with event: NSEvent) {
        if !card.frame.contains(convert(event.locationInWindow, from: nil)) { onClose() }
    }

    // Nothing below reacts while this is open.
    override func rightMouseDown(with event: NSEvent) {}
    override func scrollWheel(with event: NSEvent) {}
}

private final class QuickSwitchRow: BaseControl {
    private let isChosen: Bool
    private let onClick: () -> Void

    init(_ workspace: Workspace, number: Int?, isHighlighted: Bool, onClick: @escaping () -> Void) {
        isChosen = isHighlighted
        self.onClick = onClick
        super.init(frame: .zero)
        layer?.cornerRadius = 8
        let color = Palette.ink

        let dot = NSView()
        dot.wantsLayer = true
        dot.layer?.backgroundColor = workspace.colorId.color.cgColor
        dot.layer?.cornerRadius = 5
        let name = NSTextField(labelWithString: workspace.name)
        name.font = .systemFont(ofSize: 14)
        name.textColor = color
        name.lineBreakMode = .byTruncatingTail
        name.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let detail = NSTextField(labelWithString: [workspace.group, number.map { "⌘\($0)" }].compactMap { $0 }.joined(separator: "  "))
        detail.font = .systemFont(ofSize: 12)
        detail.textColor = color.withAlphaComponent(0.6)
        detail.lineBreakMode = .byTruncatingHead
        detail.setContentCompressionResistancePriority(.init(260), for: .horizontal)
        detail.setContentHuggingPriority(.required, for: .horizontal)

        for view in [dot, name, detail] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
            view.centerYAnchor.constraint(equalTo: centerYAnchor).isActive = true
        }
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 36),
            dot.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            dot.widthAnchor.constraint(equalToConstant: 10),
            dot.heightAnchor.constraint(equalToConstant: 10),
            name.leadingAnchor.constraint(equalTo: dot.trailingAnchor, constant: 10),
            detail.leadingAnchor.constraint(greaterThanOrEqualTo: name.trailingAnchor, constant: 8),
            detail.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10)
        ])
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(tr("工作區 \(workspace.name)\(isHighlighted ? "，已選取" : "")", "Workspace \(workspace.name)\(isHighlighted ? ", selected" : "")"))
        handleHoverStateChanged()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        super.hitTest(point) == nil ? nil : self
    }

    override func handleHoverStateChanged() {
        let color = isChosen ? Palette.selection : isHovered ? Palette.hover : .clear
        layer?.backgroundColor = color.cgColor
    }

    override func performAction() { onClick() }

    override func accessibilityPerformPress() -> Bool {
        onClick()
        return true
    }
}
