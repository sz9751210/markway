import AppKit

@MainActor
final class IconPickerGridView: NSView {

    private let scrollView = OverlayScrollView()
    private let contentView = FlippedContentView()

    private let cellSize: CGFloat = 34
    private let cellSpacing: CGFloat = 4

    private var sections: [(title: String?, count: Int)] = []
    private var titleLabels: [NSTextField] = []
    private var items: [IconPickerItemView.Content] = []
    private var frames: [NSRect] = []
    private var shown: [Int: IconPickerItemView] = [:]

    var onItemSelected: ((Int) -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setupView()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupView()
    }

    private func setupView() {
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.scrollerStyle = .overlay

        contentView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.documentView = contentView

        addSubview(scrollView)
        scrollView.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(showVisibleItems), name: NSView.boundsDidChangeNotification, object: scrollView.contentView)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    /// Selecting an item gives its position among the items of all sections.
    func setSections(_ sections: [(title: String?, items: [IconPickerItemView.Content])], selectionHandler: @escaping (Int) -> Void) {
        shown.values.forEach { $0.removeFromSuperview() }
        shown.removeAll()
        titleLabels.forEach { $0.removeFromSuperview() }
        self.sections = sections.filter { !$0.items.isEmpty }.map { (title: $0.title, count: $0.items.count) }
        items = sections.flatMap(\.items)
        onItemSelected = selectionHandler
        titleLabels = self.sections.map { section in
            let label = NSTextField(labelWithString: section.title ?? "")
            label.font = .systemFont(ofSize: 11, weight: .semibold)
            label.textColor = ThemeConstants.Colors.darkGray.withAlphaComponent(ThemeConstants.Opacity.medium)
            label.isHidden = section.title == nil
            contentView.addSubview(label)
            return label
        }
        layoutGrid()
        scrollView.contentView.scroll(to: .zero)
        scrollView.reflectScrolledClipView(scrollView.contentView)
        showVisibleItems()
    }

    override func layout() {
        super.layout()
        layoutGrid()
        showVisibleItems()
    }

    private func layoutGrid() {
        let width = bounds.width
        let columns = max(1, Int((width + cellSpacing) / (cellSize + cellSpacing)))
        let size = max(cellSize, floor((width - CGFloat(columns - 1) * cellSpacing) / CGFloat(columns)))
        frames.removeAll(keepingCapacity: true)
        var y: CGFloat = 0
        for (section, label) in zip(sections, titleLabels) {
            if section.title != nil {
                label.frame = NSRect(x: 4, y: y + (y > 0 ? 10 : 0), width: width - 8, height: 16)
                y = label.frame.maxY + 4
            }
            for index in 0..<section.count {
                frames.append(NSRect(x: CGFloat(index % columns) * (size + cellSpacing), y: y + CGFloat(index / columns) * (size + cellSpacing), width: size, height: size))
            }
            y = (frames.last?.maxY ?? y) + cellSpacing
        }
        contentView.frame = NSRect(x: 0, y: 0, width: width, height: y)
        for (index, view) in shown { view.frame = frames[index] }
    }

    /// There can be well over a thousand items, so only those in sight have a view.
    @objc private func showVisibleItems() {
        let visible = scrollView.contentView.bounds.insetBy(dx: 0, dy: -cellSize * 2)
        for (index, view) in shown where !frames[index].intersects(visible) {
            view.removeFromSuperview()
            shown[index] = nil
        }
        for (index, frame) in frames.enumerated() where shown[index] == nil && frame.intersects(visible) {
            let view = IconPickerItemView(frame: frame)
            view.configure(content: items[index])
            view.onItemSelected = { [weak self] in self?.onItemSelected?(index) }
            contentView.addSubview(view)
            shown[index] = view
        }
    }
}
