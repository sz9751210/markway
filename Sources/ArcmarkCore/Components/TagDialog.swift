import AppKit

/// The tags being edited.
struct TagDraft {
    private(set) var tags: [String]
    /// Tags in use anywhere, most used first.
    let known: [String]

    static let separators = CharacterSet(charactersIn: ",，、\n")

    /// Adds every tag in `text`, using the existing spelling of known ones.
    mutating func add(_ text: String) {
        let new = Tags.normalize(text.components(separatedBy: Self.separators)).map { tag in
            known.first { $0.lowercased() == tag.lowercased() } ?? tag
        }
        tags = Tags.normalize(tags + new)
    }

    mutating func remove(_ tag: String) {
        tags.removeAll { $0 == tag }
    }

    /// Known tags that are not chosen yet and contain `text`. Those starting with it come first.
    func suggestions(_ text: String, limit: Int = 18) -> [String] {
        let chosen = Set(tags.map { $0.lowercased() })
        let typed = (Tags.normalize([text]).first ?? "").lowercased()
        let matches = known.filter { !chosen.contains($0.lowercased()) && (typed.isEmpty || $0.lowercased().contains(typed)) }
        func isStart(_ tag: String) -> Bool { tag.lowercased().hasPrefix(typed) || tag.lowercased().contains("/" + typed) }
        return Array((matches.filter(isStart) + matches.filter { !isStart($0) }).prefix(limit))
    }
}

/// Edits tags as chips, with the existing tags below to pick from.
class TagDialog: CardDialog {
    private var draft: TagDraft
    private let onSave: ([String]) -> Void
    private let chosen = ChipFlowView()
    private let suggested = ChipFlowView()
    private let suggestedTitle = NSTextField(labelWithString: "")

    init(title: String, message: String?, tags: [String], known: [String], above: [NSView] = [],
         isOverlay: Bool = true, onSave: @escaping ([String]) -> Void) {
        draft = TagDraft(tags: tags, known: known)
        self.onSave = onSave
        super.init(title: title, message: message, confirm: tr("儲存", "Save"), isOverlay: isOverlay)
        above.forEach(add)
        suggestedTitle.font = .systemFont(ofSize: 11, weight: .semibold)
        suggestedTitle.textColor = Palette.secondaryText
        add(chosen)
        let box = makeFieldBox(placeholder: above.isEmpty ? tr("輸入標籤，例如 開發/前端", "Type a tag, such as dev/web") : tr("標籤，例如 開發/前端", "Tags, such as dev/web"))
        add(box)
        content.setCustomSpacing(16, after: box)
        add(suggestedTitle)
        content.setCustomSpacing(8, after: suggestedTitle)
        add(suggested)
        refresh()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    var tags: [String] { draft.tags }

    var suggestionLines: Int { bounds.height < 560 ? 2 : 5 }

    override func layout() {
        // Keeps the card inside a small window.
        suggested.maxLines = suggestionLines
        suggestedTitle.isHidden = suggested.isHidden || suggestionLines == 0
        super.layout()
    }

    private func refresh() {
        chosen.isHidden = draft.tags.isEmpty
        chosen.chips = draft.tags.map { tag in
            TagChip(tag, isChosen: true) { [weak self] in
                self?.draft.remove(tag)
                self?.refresh()
            }
        }
        let text = field.stringValue
        let matches = draft.suggestions(text)
        var chips = matches.map { tag in TagChip(tag, isChosen: false) { [weak self] in self?.commit(tag) } }
        let typed = Tags.normalize([text]).first
        if let typed, !(draft.known + draft.tags).contains(where: { $0.lowercased() == typed.lowercased() }) {
            chips.append(TagChip(tr("新增「\(typed)」", "Add “\(typed)”"), isChosen: false) { [weak self] in self?.commit(typed) })
        }
        suggested.chips = chips
        suggestedTitle.stringValue = typed == nil ? tr("點選現有標籤", "Your tags") : tr("符合的標籤", "Matching tags")
        suggestedTitle.isHidden = chips.isEmpty || (window != nil && suggestionLines == 0)
        suggested.isHidden = chips.isEmpty
    }

    private func commit(_ text: String) {
        draft.add(text)
        field.stringValue = ""
        refresh()
        focus()
    }

    override func save() {
        let tags = takeTags()
        close()
        onSave(tags)
    }

    /// Text that was not turned into a chip counts too.
    func takeTags() -> [String] {
        draft.add(field.stringValue)
        return draft.tags
    }

    func controlTextDidChange(_ obj: Notification) {
        guard obj.object as? NSTextField === field else { return }
        let isComposing = (field.currentEditor() as? NSTextView)?.hasMarkedText() ?? false
        if !isComposing, field.stringValue.rangeOfCharacter(from: TagDraft.separators) != nil {
            commit(field.stringValue)
        } else {
            refresh()
        }
    }

    override func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        guard control === field else { return super.control(control, textView: textView, doCommandBy: selector) }
        let isEmpty = field.stringValue.trimmingCharacters(in: .whitespaces).isEmpty
        switch selector {
        case #selector(NSResponder.insertNewline(_:)) where !isEmpty:
            commit(field.stringValue)
        case #selector(NSResponder.insertTab(_:)) where !isEmpty:
            if let first = draft.suggestions(field.stringValue).first { commit(first) }
        case #selector(NSResponder.deleteBackward(_:)) where field.stringValue.isEmpty:
            if let last = draft.tags.last {
                draft.remove(last)
                refresh()
            }
        default:
            return super.control(control, textView: textView, doCommandBy: selector)
        }
        return true
    }
}

/// Lays out chips from left to right, in as many lines as needed.
private final class ChipFlowView: NSView {
    private static let gap: CGFloat = 6
    /// Chips beyond this many lines are left out.
    var maxLines = Int.max {
        didSet { if maxLines != oldValue { needsLayout = true } }
    }

    var chips: [TagChip] = [] {
        didSet {
            oldValue.forEach { $0.removeFromSuperview() }
            chips.forEach(addSubview)
            needsLayout = true
        }
    }

    private lazy var height = heightAnchor.constraint(equalToConstant: 0)

    override var isFlipped: Bool { true }

    override func layout() {
        super.layout()
        var origin = NSPoint.zero
        var line = 1
        for chip in chips {
            let width = min(chip.fittingWidth, bounds.width)
            if line <= maxLines, origin.x > 0, origin.x + width > bounds.width {
                line += 1
                if line > maxLines { chip.isHidden = true; continue }
                origin = NSPoint(x: 0, y: origin.y + TagChip.height + Self.gap)
            }
            chip.isHidden = line > maxLines
            if chip.isHidden { continue }
            chip.frame = NSRect(origin: origin, size: NSSize(width: width, height: TagChip.height))
            origin.x += width + Self.gap
        }
        height.constant = chips.isEmpty || maxLines == 0 ? 0 : origin.y + TagChip.height
        height.isActive = true
    }
}

private final class TagChip: BaseControl {
    static let height: CGFloat = 26

    private let label = NSTextField(labelWithString: "")
    private let isChosen: Bool
    private let onClick: () -> Void

    var fittingWidth: CGFloat { ceil(label.intrinsicContentSize.width) + (isChosen ? 38 : 20) }

    init(_ text: String, isChosen: Bool, onClick: @escaping () -> Void) {
        self.isChosen = isChosen
        self.onClick = onClick
        super.init(frame: .zero)
        layer?.cornerRadius = 7
        label.stringValue = text
        label.font = .systemFont(ofSize: 12, weight: .medium)
        label.textColor = isChosen ? Palette.ink : Palette.secondaryText
        label.lineBreakMode = .byTruncatingTail
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: isChosen ? -26 : -8),
            label.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
        if isChosen {
            let cross = NSImageView(image: NSImage(systemSymbolName: "xmark", accessibilityDescription: nil)!)
            cross.symbolConfiguration = .init(pointSize: 8, weight: .bold)
            cross.contentTintColor = Palette.secondaryText
            cross.translatesAutoresizingMaskIntoConstraints = false
            addSubview(cross)
            cross.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10).isActive = true
            cross.centerYAnchor.constraint(equalTo: centerYAnchor).isActive = true
        }
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(isChosen ? tr("移除標籤 \(text)", "Remove tag \(text)") : tr("加上標籤 \(text)", "Add tag \(text)"))
        handleHoverStateChanged()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        super.hitTest(point) == nil ? nil : self
    }

    override func handleHoverStateChanged() {
        let color = isChosen ? Palette.selection : isHovered ? Palette.ink.withAlphaComponent(0.12) : Palette.fill
        layer?.backgroundColor = color.cgColor
        alphaValue = isChosen && isHovered ? 0.8 : 1
    }

    override func performAction() { onClick() }

    override func accessibilityPerformPress() -> Bool {
        onClick()
        return true
    }
}
