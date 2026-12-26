import AppKit

/// Finds duplicate bookmarks and links that no longer work, and deletes the chosen ones.
@MainActor
final class CleanupWindowController: NSWindowController, NSTableViewDataSource, NSTableViewDelegate {
    private enum Page: Int { case duplicates, broken }

    private enum Row {
        case header(String)
        case link(DuplicateGroup.Entry, detail: String)
    }

    private let model: AppModel
    private let checker: LinkChecker
    private let pages = NSSegmentedControl(labels: [tr("重複的書籤", "Duplicates"), tr("失效的連結", "Dead links")], trackingMode: .selectOne, target: nil, action: nil)
    private let info = NSTextField(wrappingLabelWithString: "")
    private let table = NSTableView()
    private let empty = NSTextField(labelWithString: "")
    private let status = NSTextField(labelWithString: "")
    private let progress = NSProgressIndicator()
    private let checkButton = NSButton(title: tr("開始檢查", "Start Check"), target: nil, action: nil)
    private let deleteButton = NSButton(title: tr("刪除", "Delete"), target: nil, action: nil)

    private var rows: [Row] = []
    private var groups: [DuplicateGroup] = []
    /// Links to delete.
    private(set) var checked: Set<UUID> = []
    /// Duplicates seen before, so a refresh keeps the choices made.
    private var known: Set<UUID> = []
    private var results: [String: LinkStatus] = [:]
    private var total = 0
    private var checking: Task<Void, Never>?

    private var page: Page { Page(rawValue: pages.selectedSegment) ?? .duplicates }

    init(model: AppModel, checker: LinkChecker = .live()) {
        self.model = model
        self.checker = checker
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 680, height: 560),
                              styleMask: [.titled, .closable, .resizable, .miniaturizable], backing: .buffered, defer: false)
        window.title = tr("整理書籤", "Clean Up Bookmarks")
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 480, height: 360)
        super.init(window: window)
        setUp()
        window.center()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func show() {
        refresh()
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func setUp() {
        guard let view = window?.contentView else { return }
        pages.selectedSegment = 0
        pages.target = self
        pages.action = #selector(pageChanged)
        info.font = .systemFont(ofSize: 12)
        info.textColor = .secondaryLabelColor
        info.isSelectable = false
        info.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        status.font = .systemFont(ofSize: 12)
        status.textColor = .secondaryLabelColor
        status.lineBreakMode = .byTruncatingTail
        status.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        empty.textColor = .secondaryLabelColor
        progress.isIndeterminate = false
        progress.controlSize = .small
        checkButton.target = self
        checkButton.action = #selector(toggleChecking)
        deleteButton.target = self
        deleteButton.action = #selector(deleteChecked)
        for button in [checkButton, deleteButton] { button.bezelStyle = .rounded }

        table.addTableColumn(NSTableColumn(identifier: .init("link")))
        table.headerView = nil
        table.style = .inset
        table.selectionHighlightStyle = .none
        table.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
        table.dataSource = self
        table.delegate = self
        let scroll = NSScrollView()
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.borderType = .noBorder

        for item in [pages, info, scroll, empty, status, progress, checkButton, deleteButton] as [NSView] {
            item.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(item)
        }
        NSLayoutConstraint.activate([
            pages.topAnchor.constraint(equalTo: view.topAnchor, constant: 14),
            pages.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            info.topAnchor.constraint(equalTo: pages.bottomAnchor, constant: 12),
            info.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            info.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            scroll.topAnchor.constraint(equalTo: info.bottomAnchor, constant: 10),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: deleteButton.topAnchor, constant: -14),
            empty.centerXAnchor.constraint(equalTo: scroll.centerXAnchor),
            empty.centerYAnchor.constraint(equalTo: scroll.centerYAnchor),
            deleteButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            deleteButton.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -16),
            checkButton.trailingAnchor.constraint(equalTo: deleteButton.leadingAnchor, constant: -8),
            checkButton.centerYAnchor.constraint(equalTo: deleteButton.centerYAnchor),
            status.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            status.centerYAnchor.constraint(equalTo: deleteButton.centerYAnchor),
            status.trailingAnchor.constraint(lessThanOrEqualTo: checkButton.leadingAnchor, constant: -12),
            progress.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            progress.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            progress.bottomAnchor.constraint(equalTo: deleteButton.topAnchor, constant: -4)
        ])
    }

    // MARK: - Content

    @objc private func pageChanged() {
        checked = []
        known = []
        refresh()
    }

    func select(broken: Bool) {
        pages.selectedSegment = broken ? 1 : 0
        pageChanged()
    }

    /// Reads the bookmarks again. Does nothing while the window is closed.
    func modelChanged() {
        if window?.isVisible == true { refresh() }
    }

    private func refresh() {
        switch page {
        case .duplicates: showDuplicates()
        case .broken: showBroken()
        }
        table.reloadData()
        updateButtons()
    }

    private func showDuplicates() {
        groups = Duplicates.groups(in: model.workspacesAndShared)
        rows = groups.flatMap { group in
            [Row.header(tr("\(group.workspaceName) · \(group.entries.count) 個相同", "\(group.workspaceName) · \(group.entries.count) the same"))] + group.entries.map { .link($0, detail: $0.path) }
        }
        let present = Set(groups.flatMap { $0.entries.map(\.link.id) })
        checked.formIntersection(present)
        // All but the first of each group are chosen at the start.
        for id in groups.flatMap({ $0.entries.dropFirst().map(\.link.id) }) where !known.contains(id) { checked.insert(id) }
        known.formUnion(present)
        info.stringValue = tr("只比對同一個工作區裡的書籤，不同工作區的相同網址會保留。勾選的會刪除，標籤會合併到保留的那一個。", "Bookmarks are compared within each workspace; the same address in two workspaces is kept. Checked bookmarks are deleted and their tags are added to the one that stays.")
        empty.stringValue = tr("沒有重複的書籤", "No duplicate bookmarks")
    }

    private func showBroken() {
        var (missing, unknown): ([Row], [Row]) = ([], [])
        var present: Set<UUID> = []
        for workspace in model.workspacesAndShared {
            for entry in Duplicates.entries(in: workspace) {
                let place = [workspace.name, entry.path].filter { !$0.isEmpty }.joined(separator: " / ")
                switch results[entry.link.url] {
                case .missing(let code)?: missing.append(.link(entry, detail: "\(code) · \(place)"))
                case .unknownHost?: unknown.append(.link(entry, detail: place))
                default: continue
                }
                present.insert(entry.link.id)
            }
        }
        rows = (missing.isEmpty ? [] : [.header(tr("找不到網頁", "Page not found"))] + missing)
            + (unknown.isEmpty ? [] : [.header(tr("找不到網站（公司內網的網站不在公司時也會列在這裡）", "Site not found (includes company sites when you are off the company network)"))] + unknown)
        checked.formIntersection(present)
        info.stringValue = tr("檢查時會連線到每個書籤的網站，但不會帶上你的登入資料。需要登入或無法確認的連結不會列出。請確認後再勾選刪除。", "The check contacts every bookmarked site, without your sign-ins. Links that need a sign-in or could not be checked are not listed. Look before you delete.")
        empty.stringValue = checking != nil ? tr("檢查中…", "Checking…") : results.isEmpty ? tr("按「開始檢查」找出打不開的連結", "Click “Start Check” to find links that no longer work") : tr("沒有發現失效的連結", "No dead links found")
    }

    private func updateButtons() {
        empty.isHidden = !rows.isEmpty
        checkButton.isHidden = page != .broken
        checkButton.title = checking == nil ? (results.isEmpty ? tr("開始檢查", "Start Check") : tr("重新檢查", "Check Again")) : tr("停止", "Stop")
        progress.isHidden = page != .broken || checking == nil
        deleteButton.title = checked.isEmpty ? tr("刪除", "Delete") : tr("刪除 \(checked.count) 個", "Delete \(checked.count)")
        deleteButton.isEnabled = !checked.isEmpty
        switch page {
        case .duplicates:
            status.stringValue = groups.isEmpty ? "" : tr("\(groups.count) 組重複", plural(groups.count, "duplicate group"))
        case .broken:
            let unclear = results.values.filter { $0 == .unclear }.count
            status.stringValue = results.isEmpty ? "" : tr("已檢查 \(results.count) / \(total)", "Checked \(results.count) of \(total)") + (unclear > 0 ? tr("，\(unclear) 個無法確認", ", \(unclear) unclear") : "")
        }
    }

    // MARK: - Actions

    func setChecked(_ id: UUID, _ isOn: Bool) {
        if isOn {
            checked.insert(id)
            // One of each group has to stay.
            if page == .duplicates, let group = groups.first(where: { $0.entries.contains { $0.link.id == id } }),
               group.entries.allSatisfy({ checked.contains($0.link.id) }),
               let other = group.entries.first(where: { $0.link.id != id }) {
                checked.remove(other.link.id)
            }
        } else {
            checked.remove(id)
        }
        table.enumerateAvailableRowViews { view, _ in
            guard let cell = view.view(atColumn: 0) as? CleanupLinkCell, let id = cell.linkId else { return }
            cell.checkbox.state = checked.contains(id) ? .on : .off
        }
        updateButtons()
    }

    @objc func deleteChecked() {
        let ids = checked
        guard !ids.isEmpty else { return }
        checked = []
        switch page {
        case .duplicates:
            var replacements: [UUID: UUID] = [:]
            for group in groups {
                guard let kept = group.entries.first(where: { !ids.contains($0.link.id) }) else { continue }
                for entry in group.entries where ids.contains(entry.link.id) { replacements[entry.link.id] = kept.link.id }
            }
            model.removeDuplicates(replacements)
        case .broken:
            model.deleteLinks(ids: ids)
        }
        refresh()
        status.stringValue = tr("已刪除 \(ids.count) 個，可以在主視窗按 ⌘Z 還原", "Deleted \(ids.count). Press ⌘Z in the main window to undo")
    }

    @objc func toggleChecking() {
        if let checking {
            checking.cancel()
            self.checking = nil
            return refresh()
        }
        let addresses = Set(model.workspacesAndShared.flatMap(Duplicates.entries).map(\.link.url))
            .filter { ["http", "https"].contains(URL(string: $0)?.scheme?.lowercased() ?? "") }
        results = [:]
        checked = []
        total = addresses.count
        progress.maxValue = Double(max(total, 1))
        progress.doubleValue = 0
        checking = Task { [weak self, checker] in
            await checker.check(Array(addresses)) { [weak self] in
                if !Task.isCancelled { self?.received($1, for: $0) }
            }
            guard let self, !Task.isCancelled else { return }
            self.checking = nil
            self.refresh()
        }
        refresh()
    }

    private func received(_ status: LinkStatus, for address: String) {
        results[address] = status
        progress.doubleValue = Double(results.count)
        // The list is only drawn again when it changes.
        switch status {
        case .missing, .unknownHost: if page == .broken { refresh() }
        case .working, .unclear: updateButtons()
        }
    }

    // MARK: - Table

    func numberOfRows(in tableView: NSTableView) -> Int { rows.count }

    func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat {
        if case .header = rows[row] { return 32 }
        return 42
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        switch rows[row] {
        case .header(let title):
            let cell = tableView.makeView(withIdentifier: CleanupHeaderCell.id, owner: nil) as? CleanupHeaderCell ?? CleanupHeaderCell()
            cell.label.stringValue = title
            return cell
        case .link(let entry, let detail):
            let cell = tableView.makeView(withIdentifier: CleanupLinkCell.id, owner: nil) as? CleanupLinkCell ?? CleanupLinkCell()
            cell.show(entry.link, detail: detail, isChecked: checked.contains(entry.link.id)) { [weak self] in
                self?.setChecked(entry.link.id, $0)
            }
            return cell
        }
    }
}

private final class CleanupHeaderCell: NSTableCellView {
    static let id = NSUserInterfaceItemIdentifier("header")
    let label = NSTextField(labelWithString: "")

    init() {
        super.init(frame: .zero)
        identifier = Self.id
        label.font = .systemFont(ofSize: 11, weight: .semibold)
        label.textColor = .secondaryLabelColor
        label.lineBreakMode = .byTruncatingTail
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4),
            label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -4)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

private final class CleanupLinkCell: NSTableCellView {
    static let id = NSUserInterfaceItemIdentifier("link")
    let checkbox = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private(set) var linkId: UUID?
    private let title = NSTextField(labelWithString: "")
    private let address = NSTextField(labelWithString: "")
    private let detail = NSTextField(labelWithString: "")
    private var onToggle: ((Bool) -> Void)?

    init() {
        super.init(frame: .zero)
        identifier = Self.id
        title.font = .systemFont(ofSize: 13)
        address.font = .systemFont(ofSize: 11)
        address.textColor = .secondaryLabelColor
        detail.font = .systemFont(ofSize: 11)
        detail.textColor = .secondaryLabelColor
        checkbox.target = self
        checkbox.action = #selector(toggled)
        for label in [title, address, detail] {
            label.lineBreakMode = .byTruncatingTail
            label.setContentCompressionResistancePriority(.init(label === detail ? 260 : 250), for: .horizontal)
        }
        detail.setContentHuggingPriority(.required, for: .horizontal)
        for view in [checkbox, title, address, detail] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            checkbox.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4),
            checkbox.centerYAnchor.constraint(equalTo: centerYAnchor),
            title.leadingAnchor.constraint(equalTo: checkbox.trailingAnchor, constant: 8),
            title.topAnchor.constraint(equalTo: topAnchor, constant: 4),
            title.trailingAnchor.constraint(lessThanOrEqualTo: detail.leadingAnchor, constant: -12),
            address.leadingAnchor.constraint(equalTo: title.leadingAnchor),
            address.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 1),
            address.trailingAnchor.constraint(lessThanOrEqualTo: detail.leadingAnchor, constant: -12),
            detail.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4),
            detail.centerYAnchor.constraint(equalTo: centerYAnchor),
            detail.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor, multiplier: 0.4)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func show(_ link: Link, detail place: String, isChecked: Bool, onToggle: @escaping (Bool) -> Void) {
        linkId = link.id
        title.stringValue = link.title
        address.stringValue = link.url
        address.toolTip = link.url
        detail.stringValue = place
        detail.toolTip = place
        checkbox.state = isChecked ? .on : .off
        checkbox.setAccessibilityLabel(tr("刪除 \(link.title)", "Delete \(link.title)"))
        self.onToggle = onToggle
    }

    @objc private func toggled() {
        onToggle?(checkbox.state == .on)
    }
}
