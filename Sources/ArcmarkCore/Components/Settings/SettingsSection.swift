import AppKit

/// A titled group of settings rows on a rounded background. Hidden rows take no space.
final class SettingsSection: NSStackView {
    private let rows = NSStackView()

    init(_ title: String, rows contents: [NSView], footer: NSView? = nil) {
        super.init(frame: .zero)
        orientation = .vertical
        alignment = .leading
        spacing = 8

        let header = NSTextField(labelWithString: title)
        header.font = .systemFont(ofSize: 13, weight: .semibold)
        header.textColor = Palette.ink
        addArrangedSubview(header)

        rows.orientation = .vertical
        rows.alignment = .leading
        rows.spacing = 0
        rows.wantsLayer = true
        rows.layer?.backgroundColor = Palette.fill.cgColor
        rows.layer?.cornerRadius = 10
        rows.layer?.borderWidth = 1
        rows.layer?.borderColor = Palette.hairline.cgColor
        rows.layer?.masksToBounds = true
        addArrangedSubview(rows)
        rows.widthAnchor.constraint(equalTo: widthAnchor).isActive = true
        for (index, content) in contents.enumerated() {
            let row = SettingsRow(content, showsDivider: index > 0)
            rows.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: rows.widthAnchor).isActive = true
        }
        if let footer {
            addArrangedSubview(footer)
            footer.widthAnchor.constraint(equalTo: widthAnchor).isActive = true
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

/// Holds one control of a section. Hide the control with `setRowHidden`, so its row goes too.
private final class SettingsRow: NSView {
    init(_ content: NSView, showsDivider: Bool) {
        super.init(frame: .zero)
        content.translatesAutoresizingMaskIntoConstraints = false
        addSubview(content)
        // Buttons and lists highlight from edge to edge, so they inset their own content.
        let isFullWidth = content is SettingsActionButton || content is NSCollectionView
        let x: CGFloat = isFullWidth ? 0 : 14
        let y: CGFloat = isFullWidth ? 0 : 8
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: leadingAnchor, constant: x),
            content.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -x),
            content.topAnchor.constraint(equalTo: topAnchor, constant: y),
            content.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -y)
        ])
        guard showsDivider else { return }
        let divider = NSView()
        divider.wantsLayer = true
        divider.layer?.backgroundColor = Palette.hairline.cgColor
        divider.translatesAutoresizingMaskIntoConstraints = false
        addSubview(divider)
        NSLayoutConstraint.activate([
            divider.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            divider.trailingAnchor.constraint(equalTo: trailingAnchor),
            divider.topAnchor.constraint(equalTo: topAnchor),
            divider.heightAnchor.constraint(equalToConstant: 1)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

extension NSView {
    /// Hides a settings control together with its row.
    func setRowHidden(_ hidden: Bool) {
        isHidden = hidden
        if let row = superview as? SettingsRow { row.isHidden = hidden }
    }
}
