import AppKit

/// Shown in place of an empty list.
final class EmptyStateView: NSStackView {
    private let icon = NSImageView()
    private let title = NSTextField(labelWithString: "")
    private let hint = NSTextField(wrappingLabelWithString: "")

    init() {
        super.init(frame: .zero)
        orientation = .vertical
        spacing = 6
        icon.symbolConfiguration = .init(pointSize: 34, weight: .light)
        icon.contentTintColor = Palette.ink.withAlphaComponent(0.28)
        title.font = .systemFont(ofSize: 15, weight: .semibold)
        title.textColor = Palette.ink.withAlphaComponent(0.75)
        hint.font = .systemFont(ofSize: 12.5)
        hint.textColor = Palette.secondaryText
        hint.alignment = .center
        hint.isSelectable = false
        for view in [icon, title, hint] { addArrangedSubview(view) }
        setCustomSpacing(12, after: icon)
        hint.widthAnchor.constraint(lessThanOrEqualToConstant: 260).isActive = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // Clicks and right-clicks go to the list below.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func show(isSearching: Bool, isShared: Bool = false) {
        icon.image = NSImage(systemSymbolName: isSearching ? "magnifyingglass" : "bookmark", accessibilityDescription: nil)
        title.stringValue = isSearching ? "找不到符合的書籤" : "這裡還沒有書籤"
        hint.stringValue = isSearching ? "試試其他關鍵字，或按 Esc 清除搜尋。" : "複製網址後按 ⌘V，\n或到「設定」匯入瀏覽器的書籤。"
        guard isShared, !isSearching else { return }
        title.stringValue = "還沒有共用書籤"
        hint.stringValue = "在任何書籤上按右鍵 →「移到共用」，\n每個工作區就都看得到。"
    }
}
