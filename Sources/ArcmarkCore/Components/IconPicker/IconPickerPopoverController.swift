import AppKit

@MainActor
final class IconPickerPopoverController: NSViewController, NSSearchFieldDelegate {

    static let size = NSSize(width: 344, height: 440)

    private let segmentedControl = NSSegmentedControl()
    private let searchField = NSSearchField()
    private let gridView = IconPickerGridView()
    private let restoreButton = NSButton()

    var showRestoreButton: Bool = false
    var startsWithSymbols = false
    var onIconSelected: ((CustomIcon) -> Void)?
    var onRestoreFavicon: (() -> Void)?
    var onFaviconPathSelected: ((String) -> Void)?

    private var cachedFavicons: [(path: String, hostname: String, image: NSImage)] = []
    private var filteredFavicons: [(path: String, hostname: String, image: NSImage)] = []

    override func loadView() {
        let container = NSView(frame: NSRect(origin: .zero, size: Self.size))
        container.wantsLayer = true
        self.view = container
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        setupSegmentedControl()
        setupSearchField()
        setupGridView()
        setupRestoreButton()
        loadCachedFavicons()
        segmentedControl.selectedSegment = startsWithSymbols ? 1 : 0
        showTab(segmentedControl.selectedSegment)
    }

    private func setupSegmentedControl() {
        segmentedControl.segmentCount = 3
        segmentedControl.setLabel(tr("表情符號", "Emoji"), forSegment: 0)
        segmentedControl.setLabel(tr("圖示", "Icons"), forSegment: 1)
        segmentedControl.setLabel(tr("網站圖示", "Site icons"), forSegment: 2)
        segmentedControl.selectedSegment = 0
        segmentedControl.segmentStyle = .texturedRounded
        segmentedControl.target = self
        segmentedControl.action = #selector(segmentChanged(_:))
        segmentedControl.translatesAutoresizingMaskIntoConstraints = false

        view.addSubview(segmentedControl)

        NSLayoutConstraint.activate([
            segmentedControl.topAnchor.constraint(equalTo: view.topAnchor, constant: ThemeConstants.Spacing.medium),
            segmentedControl.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: ThemeConstants.Spacing.medium),
            segmentedControl.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -ThemeConstants.Spacing.medium),
        ])
    }

    private func setupSearchField() {
        searchField.translatesAutoresizingMaskIntoConstraints = false
        searchField.delegate = self
        searchField.sendsSearchStringImmediately = true

        view.addSubview(searchField)

        NSLayoutConstraint.activate([
            searchField.topAnchor.constraint(equalTo: segmentedControl.bottomAnchor, constant: ThemeConstants.Spacing.medium),
            searchField.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: ThemeConstants.Spacing.medium),
            searchField.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -ThemeConstants.Spacing.medium),
        ])
    }

    private func setupGridView() {
        gridView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(gridView)

        NSLayoutConstraint.activate([
            gridView.topAnchor.constraint(equalTo: searchField.bottomAnchor, constant: ThemeConstants.Spacing.medium),
            gridView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: ThemeConstants.Spacing.medium),
            gridView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -ThemeConstants.Spacing.medium),
        ])
    }

    private func setupRestoreButton() {
        restoreButton.title = tr("還原", "Reset")
        restoreButton.bezelStyle = .rounded
        restoreButton.target = self
        restoreButton.action = #selector(restoreTapped)
        restoreButton.translatesAutoresizingMaskIntoConstraints = false
        restoreButton.isHidden = !showRestoreButton

        view.addSubview(restoreButton)

        NSLayoutConstraint.activate([
            restoreButton.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            restoreButton.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -ThemeConstants.Spacing.medium),
        ])

        updateGridBottomConstraint()
    }

    private func updateGridBottomConstraint() {
        restoreButton.isHidden = !showRestoreButton

        for constraint in view.constraints where constraint.firstItem === gridView && constraint.firstAttribute == .bottom {
            constraint.isActive = false
        }

        if showRestoreButton {
            gridView.bottomAnchor.constraint(equalTo: restoreButton.topAnchor, constant: -ThemeConstants.Spacing.medium).isActive = true
        } else {
            gridView.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -ThemeConstants.Spacing.medium).isActive = true
        }
    }

    private func loadCachedFavicons() {
        let iconsDir = DataStore.defaultBaseDirectory.appendingPathComponent("Icons", isDirectory: true)

        guard FileManager.default.fileExists(atPath: iconsDir.path) else { return }
        guard let files = try? FileManager.default.contentsOfDirectory(at: iconsDir, includingPropertiesForKeys: nil) else { return }

        for file in files {
            guard file.pathExtension == "ico" || file.pathExtension == "png" else { continue }
            if let image = NSImage(contentsOf: file) {
                let hostname = file.deletingPathExtension().lastPathComponent
                    .replacingOccurrences(of: "_", with: ":")
                cachedFavicons.append((path: file.path, hostname: hostname, image: image))
            }
        }

        cachedFavicons.sort { $0.hostname.localizedCaseInsensitiveCompare($1.hostname) == .orderedAscending }
        filteredFavicons = cachedFavicons
    }

    @objc private func segmentChanged(_ sender: NSSegmentedControl) {
        showTab(sender.selectedSegment)
    }

    private func showTab(_ index: Int) {
        let placeholders = [tr("搜尋，或貼上表情符號", "Search, or paste an emoji"), tr("搜尋圖示，例如 工作", "Search icons, such as work"),
                            tr("搜尋網站圖示…", "Search site icons…")]
        searchField.placeholderString = placeholders[index]
        searchField.stringValue = ""
        showIcons()
    }

    private func showIcons() {
        switch segmentedControl.selectedSegment {
        case 0: show(IconPickerConstants.emojiGroups, IconPickerConstants.emojis(matching:), as: IconPickerItemView.Content.emoji, CustomIcon.emoji)
        case 1: show(IconPickerConstants.symbolGroups, IconPickerConstants.symbols(matching:), as: IconPickerItemView.Content.sfSymbol, CustomIcon.sfSymbol)
        default: filterAndShowFavicons()
        }
    }

    /// Shows every group with its title, or what the search finds.
    private func show(_ groups: [IconPickerConstants.Group], _ find: (String) -> [String],
                      as content: (String) -> IconPickerItemView.Content, _ icon: @escaping (String) -> CustomIcon) {
        let query = searchField.stringValue
        let isSearching = !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let sections: [(title: String?, icons: [String])] = isSearching ? [(nil, find(query))] : groups.map { ($0.title, $0.icons) }
        let icons = sections.flatMap(\.icons)
        gridView.setSections(sections.map { ($0.title, $0.icons.map(content)) }) { [weak self] index in
            self?.onIconSelected?(icon(icons[index]))
            self?.dismissPopover()
        }
    }

    private func filterAndShowFavicons() {
        let query = searchField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if query.isEmpty {
            filteredFavicons = cachedFavicons
        } else {
            filteredFavicons = cachedFavicons.filter { $0.hostname.lowercased().contains(query) }
        }

        let items = filteredFavicons.map { IconPickerItemView.Content.favicon($0.image) }
        gridView.setSections([(nil, items)]) { [weak self] index in
            guard let self, index < self.filteredFavicons.count else { return }
            let path = self.filteredFavicons[index].path
            self.onFaviconPathSelected?(path)
            self.dismissPopover()
        }
    }

    // MARK: - NSSearchFieldDelegate

    func controlTextDidChange(_ obj: Notification) {
        showIcons()
    }

    @objc private func restoreTapped() {
        onRestoreFavicon?()
        dismissPopover()
    }

    private func dismissPopover() {
        if let popover = view.window?.parent?.contentViewController?.presentedViewControllers?.first(where: { $0 === self }) {
            popover.dismiss(nil)
        } else {
            view.window?.close()
        }
    }
}
