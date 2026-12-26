import AppKit

/// A card over a dimmed window, with a title, content and two buttons. Enter saves and Esc cancels.
@MainActor
class CardDialog: NSView, NSTextFieldDelegate {
    var onClose: (() -> Void)?

    let field = NSTextField(string: "")
    let content = NSStackView()
    private let card = NSView()

    /// Without `isOverlay` it fills a window of its own, which is not dimmed.
    init(title: String, message: String?, confirm: String, isOverlay: Bool = true) {
        super.init(frame: .zero)
        wantsLayer = true
        if isOverlay { layer?.backgroundColor = NSColor.black.withAlphaComponent(Palette.isDark ? 0.4 : 0.18).cgColor }
        card.addFloatingShadow(opacity: 0.25, radius: 30, y: -12)
        card.layer?.backgroundColor = Palette.raised.cgColor
        card.layer?.cornerRadius = 14
        card.layer?.borderWidth = 1
        card.layer?.borderColor = Palette.hairline.cgColor

        let titleLabel = NSTextField(labelWithString: title)
        titleLabel.font = .systemFont(ofSize: 15, weight: .semibold)
        titleLabel.textColor = Palette.ink
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        content.orientation = .vertical
        content.alignment = .leading
        content.spacing = 12
        add(titleLabel)
        if let message {
            let label = NSTextField(wrappingLabelWithString: message)
            label.font = .systemFont(ofSize: 12)
            label.textColor = Palette.secondaryText
            label.isSelectable = false
            label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            add(label)
            content.setCustomSpacing(4, after: titleLabel)
        }

        let cancel = PillButton(title: tr("取消", "Cancel"), symbol: nil)
        cancel.image = nil
        cancel.onClick = { [weak self] in self?.close() }
        let save = PillButton(title: confirm, symbol: nil, isProminent: true)
        save.image = nil
        save.onClick = { [weak self] in self?.save() }
        let buttons = NSStackView(views: [cancel, save])
        buttons.spacing = 8

        addSubview(card)
        for view in [card, content, buttons] as [NSView] { view.translatesAutoresizingMaskIntoConstraints = false }
        card.addSubview(content)
        card.addSubview(buttons)
        let width = card.widthAnchor.constraint(equalToConstant: 440)
        width.priority = .init(400)
        let top = card.topAnchor.constraint(equalTo: topAnchor, constant: isOverlay ? 110 : 40)
        top.priority = .init(400)
        NSLayoutConstraint.activate([
            width, top,
            card.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor, constant: -24),
            card.centerXAnchor.constraint(equalTo: centerXAnchor),
            card.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor, constant: -12),
            content.topAnchor.constraint(equalTo: card.topAnchor, constant: 20),
            content.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 20),
            content.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -20),
            buttons.topAnchor.constraint(equalTo: content.bottomAnchor, constant: 20),
            buttons.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -16),
            buttons.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -16)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Adds a view as wide as the card's content.
    func add(_ view: NSView) {
        content.addArrangedSubview(view)
        view.widthAnchor.constraint(equalTo: content.widthAnchor).isActive = true
    }

    /// The text field in a rounded box, for subclasses to add.
    func makeFieldBox(placeholder: String) -> NSView {
        field.delegate = self
        return Self.makeBox(field, placeholder: placeholder, isAccented: true)
    }

    static func makeBox(_ field: NSTextField, placeholder: String, isAccented: Bool) -> NSView {
        field.placeholderAttributedString = NSAttributedString(string: placeholder, attributes: [
            .font: NSFont.systemFont(ofSize: 14), .foregroundColor: Palette.ink.withAlphaComponent(0.4)
        ])
        field.setAccessibilityLabel(placeholder)
        field.font = .systemFont(ofSize: 14)
        field.textColor = Palette.ink
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.usesSingleLineMode = true
        field.cell?.isScrollable = true
        let box = NSView()
        box.wantsLayer = true
        box.layer?.backgroundColor = Palette.fill.cgColor
        box.layer?.cornerRadius = 9
        box.layer?.borderWidth = 1.5
        box.layer?.borderColor = (isAccented ? Palette.accent : Palette.hairline).cgColor
        field.translatesAutoresizingMaskIntoConstraints = false
        box.addSubview(field)
        NSLayoutConstraint.activate([
            box.heightAnchor.constraint(equalToConstant: 38),
            field.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: 10),
            field.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -10),
            field.centerYAnchor.constraint(equalTo: box.centerYAnchor)
        ])
        return box
    }

    func focus() {
        window?.makeFirstResponder(field)
    }

    func close() {
        onClose?()
    }

    func save() {}

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.insertNewline(_:)): save()
        case #selector(NSResponder.cancelOperation(_:)): close()
        default: return false
        }
        return true
    }

    // Nothing below reacts while this is open.
    override var mouseDownCanMoveWindow: Bool { false }
    override func mouseDown(with event: NSEvent) {}
    override func rightMouseDown(with event: NSEvent) {}
    override func scrollWheel(with event: NSEvent) {}
}

/// Asks for one line of text. Empty text cannot be saved.
final class TextDialog: CardDialog {
    private let onSave: (String) -> Void

    init(title: String, message: String? = nil, value: String = "", placeholder: String, confirm: String = tr("儲存", "Save"), onSave: @escaping (String) -> Void) {
        self.onSave = onSave
        super.init(title: title, message: message, confirm: confirm)
        add(makeFieldBox(placeholder: placeholder))
        field.stringValue = value
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func save() {
        let text = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return NSSound.beep() }
        close()
        onSave(text)
    }
}
