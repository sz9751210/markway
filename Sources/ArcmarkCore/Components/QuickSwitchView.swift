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
        layer?.backgroundColor = NSColor.black.withAlphaComponent(0.25).cgColor

        card.wantsLayer = true
        card.layer?.backgroundColor = NSColor.white.cgColor
        card.layer?.cornerRadius = ThemeConstants.CornerRadius.large
        field.placeholderAttributedString = NSAttributedString(string: "輸入工作區或群組名稱", attributes: [
            .font: NSFont.systemFont(ofSize: 16), .foregroundColor: ThemeConstants.Colors.darkGray.withAlphaComponent(0.5)
        ])
        field.font = .systemFont(ofSize: 16)
        field.textColor = ThemeConstants.Colors.darkGray
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.delegate = self
        field.setAccessibilityLabel("快速切換工作區")
        rows.orientation = .vertical
        rows.alignment = .leading
        rows.spacing = 2

        addSubview(card)
        card.addSubview(field)
        card.addSubview(rows)
        for view in [card, field, rows] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
        }
        let width = card.widthAnchor.constraint(equalToConstant: 440)
        width.priority = .init(400)
        NSLayoutConstraint.activate([
            width,
            card.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor, constant: -24),
            card.centerXAnchor.constraint(equalTo: centerXAnchor),
            card.topAnchor.constraint(equalTo: topAnchor, constant: 60),
            field.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 16),
            field.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -16),
            field.topAnchor.constraint(equalTo: card.topAnchor, constant: 14),
            rows.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 8),
            rows.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -8),
            rows.topAnchor.constraint(equalTo: field.bottomAnchor, constant: 12),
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
            let number = workspaces.firstIndex { $0.id == workspace.id }.flatMap { $0 < 9 ? $0 + 1 : nil }
            let row = QuickSwitchRow(workspace, number: number, isHighlighted: index == highlighted) { [weak self] in
                self?.onChoose(workspace.id)
            }
            rows.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: rows.widthAnchor).isActive = true
        }
        if results.isEmpty {
            let label = NSTextField(labelWithString: "  找不到符合的工作區")
            label.textColor = ThemeConstants.Colors.darkGray.withAlphaComponent(0.6)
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
        layer?.cornerRadius = ThemeConstants.CornerRadius.small
        let color = isHighlighted ? NSColor.white : ThemeConstants.Colors.darkGray

        let dot = NSView()
        dot.wantsLayer = true
        dot.layer?.backgroundColor = workspace.colorId.color.cgColor
        dot.layer?.cornerRadius = 6
        dot.layer?.borderWidth = 1.5
        dot.layer?.borderColor = NSColor.black.withAlphaComponent(0.2).cgColor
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
            heightAnchor.constraint(equalToConstant: 32),
            dot.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            dot.widthAnchor.constraint(equalToConstant: 12),
            dot.heightAnchor.constraint(equalToConstant: 12),
            name.leadingAnchor.constraint(equalTo: dot.trailingAnchor, constant: 10),
            detail.leadingAnchor.constraint(greaterThanOrEqualTo: name.trailingAnchor, constant: 8),
            detail.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10)
        ])
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel("工作區 \(workspace.name)\(isHighlighted ? "，已選取" : "")")
        handleHoverStateChanged()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        super.hitTest(point) == nil ? nil : self
    }

    override func handleHoverStateChanged() {
        let opacity: CGFloat = isChosen ? 0.85 : (isHovered ? 0.1 : 0)
        layer?.backgroundColor = ThemeConstants.Colors.darkGray.withAlphaComponent(opacity).cgColor
    }

    override func performAction() { onClick() }

    override func accessibilityPerformPress() -> Bool {
        onClick()
        return true
    }
}
