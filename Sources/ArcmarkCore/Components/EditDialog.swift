import AppKit

/// Everything about a bookmark that can be edited: title, address, description and tags.
final class EditDialog: TagDialog {
    struct Entry: Equatable {
        var title: String
        var url: String
        var details: String
        var tags: [String]
    }

    let titleField = NSTextField(string: "")
    let urlField = NSTextField(string: "")
    let detailsField = NSTextField(string: "")
    private let detailsHeight: NSLayoutConstraint
    private let detailsTextHeight: NSLayoutConstraint
    private var focusObservation: NSKeyValueObservation?
    private let onEdit: (Entry) -> Void

    init(link: Link, known: [String], onSave: @escaping (Entry) -> Void) {
        onEdit = onSave
        let titleBox = Self.makeBox(titleField, placeholder: tr("名稱", "Title"), isAccented: false)
        let urlBox = Self.makeBox(urlField, placeholder: "https://example.com", isAccented: false)
        let detailsBox = Self.makeBox(detailsField, placeholder: tr("說明（選填，可以搜尋）", "Description (optional, searchable)"), isAccented: false)
        // Two lines, unlike the other fields.
        detailsField.usesSingleLineMode = false
        detailsField.cell?.isScrollable = false
        detailsField.cell?.wraps = true
        detailsField.lineBreakMode = .byWordWrapping
        detailsField.maximumNumberOfLines = 2
        detailsBox.constraints.filter { $0.firstAttribute == .height && $0.firstItem === detailsBox }.forEach { $0.isActive = false }
        detailsHeight = detailsBox.heightAnchor.constraint(equalToConstant: 56)
        detailsHeight.isActive = true
        detailsTextHeight = detailsField.heightAnchor.constraint(equalToConstant: 36)
        detailsTextHeight.isActive = true
        titleField.stringValue = link.title
        urlField.stringValue = link.url
        detailsField.stringValue = link.details
        super.init(title: tr("編輯書籤", "Edit Bookmark"), message: nil, tags: link.tags, known: known,
                   above: [titleBox, urlBox, detailsBox], onSave: { _ in })
        let fields = [titleField, urlField, detailsField, field]
        for (index, one) in fields.enumerated() {
            one.delegate = self
            one.nextKeyView = fields[(index + 1) % fields.count]
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var suggestionLines: Int { bounds.height < 500 ? 0 : bounds.height < 640 ? 1 : 3 }

    override func layout() {
        let isSmall = bounds.height < 500
        detailsHeight.constant = isSmall ? 38 : 56
        detailsTextHeight.constant = isSmall ? 18 : 36
        super.layout()
    }

    /// The colored border follows the cursor.
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        focusObservation = window?.observe(\.firstResponder, options: [.initial, .new]) { [weak self] _, _ in
            // The text field is only known once the change is complete.
            DispatchQueue.main.async { self?.markFocus() }
        }
    }

    private func markFocus() {
        let responder = window?.firstResponder
        let focused = (responder as? NSTextView)?.delegate as? NSTextField ?? responder as? NSTextField
        for one in [titleField, urlField, detailsField, field] {
            one.superview?.layer?.borderColor = (one === focused ? Palette.accent : Palette.hairline).cgColor
        }
    }

    func focusFirst() {
        window?.makeFirstResponder(titleField)
    }

    override func save() {
        func text(_ field: NSTextField) -> String {
            field.stringValue.components(separatedBy: .newlines).joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let address = text(urlField)
        guard let url = URL(string: address), !address.isEmpty else {
            NSSound.beep()
            window?.makeFirstResponder(urlField)
            return
        }
        let title = text(titleField)
        let entry = Entry(title: title.isEmpty ? url.host ?? address : title, url: address, details: text(detailsField), tags: takeTags())
        close()
        onEdit(entry)
    }
}
