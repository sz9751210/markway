//
//  SettingsContentViewController.swift
//  Arcmark
//

import AppKit
import ServiceManagement
import UniformTypeIdentifiers

final class SettingsContentViewController: NSViewController {
    // Color constants
    private var sectionHeaderColor: NSColor { Palette.secondaryText }
    private var regularTextColor: NSColor { Palette.ink }

    private let languagePopup = NSPopUpButton()

    // Browser section
    private let browserPopup = NSPopUpButton()
    private var browsers: [BrowserInfo] = []

    // Window settings section - custom components
    private let alwaysOnTopToggle = CustomToggle(title: tr("視窗保持在最上層", "Keep window on top"))
    private let attachSidebarToggle = CustomToggle(title: tr("以側邊欄貼齊瀏覽器視窗", "Attach to the browser window as a sidebar"))
    private let sidebarPositionSelector = SidebarPositionSelector()

    // Display section
    private let tooltipsToggle = CustomToggle(title: tr("滑鼠停留時顯示完整網址", "Show the full address on hover"))
    private let loginToggle = CustomToggle(title: tr("登入 Mac 時自動啟動", "Open at login"))
    private let collapseToggle = CustomToggle(title: tr("開啟 Markway 時收合所有資料夾", "Collapse all folders when Markway opens"))
    private let swipeToSwitchToggle = CustomToggle(title: tr("滑動切換工作區", "Swipe to switch workspaces"))

    // Keyboard Shortcuts section
    private let shortcutRecorder = ShortcutRecorderView()
    private let searchShortcutRecorder = ShortcutRecorderView()
    private let captureShortcutRecorder = ShortcutRecorderView()

    // Workspace management section
    private let workspaceCollectionView = WorkspaceContextMenuCollectionView()
    private var workspaceCollectionViewHeightConstraint: NSLayoutConstraint?
    private var contextWorkspaceId: UUID?
    private var inlineRenameWorkspaceId: UUID?
    private let workspaceDropIndicator = DropIndicatorView()

    // Permissions section
    private let permissionStatusLabel = NSTextField(labelWithString: "")
    private let openSettingsButton = SettingsActionButton(title: tr("打開系統設定", "Open System Settings"), symbol: "gearshape")
    private let refreshStatusButton = SettingsActionButton(title: tr("重新整理狀態", "Refresh Status"), symbol: "arrow.clockwise")

    // Import & Export section
    private let browserImportButton = SettingsActionButton(title: tr("從已安裝的瀏覽器匯入…", "Import from an Installed Browser…"), symbol: "globe")
    private let importButton = SettingsActionButton(title: tr("從 Arc 瀏覽器匯入", "Import from Arc"), symbol: "square.and.arrow.down")
    private let chromeImportButton = SettingsActionButton(title: tr("從匯出的 HTML 檔匯入…", "Import an Exported HTML File…"), symbol: "doc.text")
    private let chromeHelpButton = CustomTextButton(title: tr("如何從瀏覽器匯出書籤（英文）", "How to export bookmarks from a browser"))
    private let chromeHelpIcon = NSImageView()
    private let importStatusLabel = NSTextField(labelWithString: "")

    // App Version section
    private let versionLabel = NSTextField(labelWithString: "")
    private let cleanupButton = SettingsActionButton(title: tr("找出重複與失效的書籤…", "Find Duplicates and Dead Links…"), symbol: "sparkles")
    private let exportButton = SettingsActionButton(title: tr("匯出成 HTML…", "Export as HTML…"), symbol: "square.and.arrow.up")
    private let backupButton = SettingsActionButton(title: tr("建立完整備份…", "Create a Full Backup…"), symbol: "externaldrive")
    private let restoreButton = SettingsActionButton(title: tr("從備份還原…", "Restore from a Backup…"), symbol: "clock.arrow.circlepath")
    private let exportStatusLabel = NSTextField(wrappingLabelWithString: tr("匯出的 HTML 檔可以匯入其他瀏覽器。完整備份還包含筆記、標籤、顏色和瀏覽器設定。", "HTML files can be imported into other browsers. A full backup also has notes, tags, colors and browser choices."))
    private let checkForUpdatesButton = SettingsActionButton(title: tr("檢查更新…", "Check for Updates…"), symbol: "arrow.triangle.2.circlepath")
    // Sync section
    private let startSyncButton = SettingsActionButton(title: tr("開始同步…", "Start Syncing…"), symbol: "arrow.triangle.2.circlepath.icloud")
    private let syncNowButton = SettingsActionButton(title: tr("立即同步", "Sync Now"), symbol: "arrow.clockwise")
    private let syncWorkspacesButton = SettingsActionButton(title: tr("選擇要同步的工作區…", "Choose Workspaces to Sync…"), symbol: "checklist")
    private let stopSyncButton = SettingsActionButton(title: tr("停止同步…", "Stop Syncing…"), symbol: "xmark.circle")
    private let syncStatusLabel = NSTextField(wrappingLabelWithString: "")
    var sync: SyncService? {
        didSet {
            sync?.onStatusChange = { [weak self] in self?.updateSyncStatus() }
            updateSyncStatus()
        }
    }
    var updater: AppUpdater? {
        didSet { checkForUpdatesButton.setRowHidden(updater == nil) }
    }

    // Reference to AppModel (will be set from MainViewController)
    weak var appModel: AppModel? {
        didSet {
            reloadWorkspaces()
        }
    }

    // Called by MainViewController when workspaces change
    func notifyWorkspacesChanged() {
        reloadWorkspaces()
    }

    // Scroll view
    private let scrollView = OverlayScrollView()
    private let contentView = FlippedContentView()

    override func loadView() {
        let view = NSView()
        view.wantsLayer = true
        self.view = view
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        setupScrollView()
        setupWorkspaceCollectionView()
        setupUI()
        loadPreferences()
        loadBrowsers()
        updatePermissionStatus()
        reloadWorkspaces()

        // Observe app activation to refresh permission status
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(applicationDidBecomeActive),
            name: NSApplication.didBecomeActiveNotification,
            object: nil
        )

        // Observe scroll bounds changes to refresh hover states
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleWorkspaceScrollBoundsChanged),
            name: NSView.boundsDidChangeNotification,
            object: scrollView.contentView
        )
    }

    override func viewDidAppear() {
        super.viewDidAppear()
        // Re-check permissions when view appears
        updatePermissionStatus()
    }

    @objc private func applicationDidBecomeActive() {
        loginToggle.isOn = LoginItem.isOn
        // Re-check permissions when app becomes active (user may have granted in System Settings)
        updatePermissionStatus()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    private func setupScrollView() {
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.documentView = contentView
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.scrollerStyle = .overlay
        scrollView.drawsBackground = false

        contentView.translatesAutoresizingMaskIntoConstraints = false

        view.addSubview(scrollView)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }

    private func setupWorkspaceCollectionView() {
        let layout = ListFlowLayout(metrics: ListMetrics())
        workspaceCollectionView.collectionViewLayout = layout
        workspaceCollectionView.translatesAutoresizingMaskIntoConstraints = false
        workspaceCollectionView.dataSource = self
        workspaceCollectionView.delegate = self
        workspaceCollectionView.isSelectable = true  // Changed to true to enable drag and drop
        workspaceCollectionView.allowsMultipleSelection = false
        workspaceCollectionView.backgroundColors = [.clear]
        workspaceCollectionView.workspacesProvider = { [weak self] in
            self?.appModel?.workspaces ?? []
        }

        // Set up context menu handler
        workspaceCollectionView.onRightClick = { [weak self] workspaceId, event in
            self?.showWorkspaceContextMenu(for: workspaceId, at: event)
        }

        // Register the workspace item
        workspaceCollectionView.register(
            WorkspaceCollectionViewItem.self,
            forItemWithIdentifier: NSUserInterfaceItemIdentifier("WorkspaceItem")
        )

        // Register for drag types
        workspaceCollectionView.registerForDraggedTypes([workspacePasteboardType])
        workspaceCollectionView.setDraggingSourceOperationMask(.move, forLocal: true)

        // Setup drop indicator
        workspaceDropIndicator.translatesAutoresizingMaskIntoConstraints = false
        workspaceCollectionView.addSubview(workspaceDropIndicator)
    }

    private func setupUI() {
        for (toggle, action) in [
            (alwaysOnTopToggle, #selector(alwaysOnTopChanged)), (attachSidebarToggle, #selector(attachSidebarChanged)),
            (loginToggle, #selector(loginChanged)), (tooltipsToggle, #selector(tooltipsChanged)), (collapseToggle, #selector(collapseChanged)), (swipeToSwitchToggle, #selector(swipeToSwitchChanged))
        ] {
            toggle.target = self
            toggle.action = action
            toggle.heightAnchor.constraint(equalToConstant: 26).isActive = true
        }
        for (button, action) in [
            (openSettingsButton, #selector(openAccessibilitySettings)), (refreshStatusButton, #selector(refreshPermissionStatus)),
            (browserImportButton, #selector(importFromInstalledBrowser)), (importButton, #selector(importFromArc)),
            (chromeImportButton, #selector(importFromChrome)), (exportButton, #selector(exportHTML)),
            (cleanupButton, #selector(openCleanup)), (backupButton, #selector(saveBackup)), (restoreButton, #selector(restoreBackup)),
            (startSyncButton, #selector(startSync)), (syncNowButton, #selector(syncNow)),
            (syncWorkspacesButton, #selector(chooseSyncedWorkspaces)), (stopSyncButton, #selector(stopSync)),
            (checkForUpdatesButton, #selector(checkForUpdates))
        ] {
            button.target = self
            button.action = action
        }
        sidebarPositionSelector.onPositionChanged = { [weak self] _ in self?.sidebarPositionChanged() }
        shortcutRecorder.title = tr("顯示或隱藏視窗", "Show or hide the window")
        shortcutRecorder.onShortcutChanged = { GlobalShortcut.toggleWindow.save($0) }
        searchShortcutRecorder.title = tr("全域搜尋視窗", "Search window")
        searchShortcutRecorder.onShortcutChanged = { GlobalShortcut.search.save($0) }
        captureShortcutRecorder.title = tr("收藏瀏覽器目前的網頁", "Save the browser's current page")
        captureShortcutRecorder.onShortcutChanged = { GlobalShortcut.capture.save($0) }

        let browserRow = popupRow(tr("沒有另外指定的工作區使用", "Used by workspaces without their own"), browserPopup, #selector(browserChanged))
        let languageRow = popupRow(tr("介面語言", "Interface language"), languagePopup, #selector(languageChanged))
        for choice in AppLanguage.Choice.allCases {
            languagePopup.addItem(withTitle: choice.title)
            languagePopup.lastItem?.representedObject = choice.rawValue
        }
        languagePopup.selectItem(at: AppLanguage.Choice.allCases.firstIndex(of: AppLanguage.choice) ?? 0)
        updateAppearance(of: languagePopup)

        permissionStatusLabel.font = .systemFont(ofSize: 13, weight: .medium)
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? tr("未知", "Unknown")
        versionLabel.stringValue = "Markway \(version)"
        versionLabel.font = .systemFont(ofSize: 13)
        versionLabel.textColor = regularTextColor

        chromeHelpIcon.image = NSImage(systemSymbolName: "info.circle", accessibilityDescription: nil)
        chromeHelpIcon.contentTintColor = sectionHeaderColor
        chromeHelpButton.target = self
        chromeHelpButton.action = #selector(openChromeExportInstructions)
        let helpRow = NSStackView(views: [chromeHelpIcon, chromeHelpButton])
        helpRow.spacing = 4
        for label in [importStatusLabel, exportStatusLabel, syncStatusLabel] {
            label.font = .systemFont(ofSize: 12)
            label.textColor = sectionHeaderColor
            label.maximumNumberOfLines = 0
            label.lineBreakMode = .byWordWrapping
            label.isSelectable = false
            label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        }
        importStatusLabel.isHidden = true
        let importFooter = NSStackView(views: [importStatusLabel, helpRow])
        importFooter.orientation = .vertical
        importFooter.alignment = .leading
        importFooter.spacing = 6

        let title = NSTextField(labelWithString: tr("設定", "Settings"))
        title.font = .systemFont(ofSize: 21, weight: .bold)
        title.textColor = regularTextColor

        let sections: [NSView] = [
            title,
            SettingsSection(tr("語言", "Language"), rows: [languageRow]),
            SettingsSection(tr("視窗", "Window"), rows: [alwaysOnTopToggle, attachSidebarToggle, sidebarPositionSelector]),
            SettingsSection(tr("快捷鍵與顯示", "Shortcuts and display"), rows: [shortcutRecorder, searchShortcutRecorder, captureShortcutRecorder, loginToggle, collapseToggle, tooltipsToggle, swipeToSwitchToggle]),
            SettingsSection(tr("管理工作區", "Manage workspaces"), rows: [workspaceCollectionView]),
            SettingsSection(tr("預設瀏覽器", "Default browser"), rows: [browserRow]),
            SettingsSection(tr("在多台 Mac 之間同步", "Sync between Macs"), rows: [startSyncButton, syncNowButton, syncWorkspacesButton, stopSyncButton], footer: syncStatusLabel),
            SettingsSection(tr("匯入", "Import"), rows: [browserImportButton, importButton, chromeImportButton], footer: importFooter),
            SettingsSection(tr("整理", "Clean up"), rows: [cleanupButton]),
            SettingsSection(tr("匯出與備份", "Export and backup"), rows: [exportButton, backupButton, restoreButton], footer: exportStatusLabel),
            SettingsSection(tr("權限", "Permissions"), rows: [permissionStatusLabel, refreshStatusButton, openSettingsButton]),
            SettingsSection(tr("版本", "Version"), rows: [versionLabel, checkForUpdatesButton])
        ]
        checkForUpdatesButton.setRowHidden(updater == nil)
        updateSyncStatus()
        let stack = NSStackView(views: sections)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 26
        stack.setCustomSpacing(18, after: title)
        stack.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(stack)
        for section in sections {
            section.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }
        NSLayoutConstraint.activate([
            contentView.widthAnchor.constraint(equalTo: scrollView.contentView.widthAnchor),
            contentView.bottomAnchor.constraint(equalTo: stack.bottomAnchor, constant: 32),
            stack.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 2),
            stack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 14),
            stack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -14)
        ])

        // Updated when the number of workspaces changes.
        workspaceCollectionViewHeightConstraint = workspaceCollectionView.heightAnchor.constraint(equalToConstant: 0)
        workspaceCollectionViewHeightConstraint?.isActive = true
    }

    private func popupRow(_ text: String, _ popup: NSPopUpButton, _ action: Selector) -> NSView {
        popup.target = self
        popup.action = action
        popup.isBordered = false
        popup.focusRingType = .none
        if #available(macOS 14.0, *) {
            popup.contentTintColor = regularTextColor
        }
        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: 13)
        label.textColor = regularTextColor
        label.lineBreakMode = .byTruncatingTail
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        label.setContentHuggingPriority(.init(1), for: .horizontal)
        return NSStackView(views: [label, popup])
    }

    @objc private func languageChanged() {
        guard let id = languagePopup.selectedItem?.representedObject as? String,
              let choice = AppLanguage.Choice(rawValue: id), choice != AppLanguage.choice else { return }
        updateAppearance(of: languagePopup)
        AppLanguage.choice = choice
    }

    func updateSyncStatus() {
        let isOn = sync?.isOn == true
        startSyncButton.setRowHidden(isOn)
        [syncNowButton, syncWorkspacesButton, stopSyncButton].forEach { $0.setRowHidden(!isOn) }
        syncStatusLabel.stringValue = Self.syncText(sync)
    }

    private func loadPreferences() {
        // Load Always on Top state
        let alwaysOnTopEnabled = UserDefaults.standard.bool(forKey: UserDefaultsKeys.alwaysOnTopEnabled)
        alwaysOnTopToggle.isOn = alwaysOnTopEnabled

        // Load Attach to Sidebar state
        let attachmentEnabled = UserDefaults.standard.bool(forKey: UserDefaultsKeys.sidebarAttachmentEnabled)
        attachSidebarToggle.isOn = attachmentEnabled

        // Load sidebar position
        let positionString = UserDefaults.standard.string(forKey: UserDefaultsKeys.sidebarPosition) ?? "right"
        sidebarPositionSelector.selectedPosition = positionString

        // Load keyboard shortcut
        shortcutRecorder.configure(shortcut: GlobalShortcut.toggleWindow.current)
        searchShortcutRecorder.configure(shortcut: GlobalShortcut.search.current)
        captureShortcutRecorder.configure(shortcut: GlobalShortcut.capture.current)
        loginToggle.isOn = LoginItem.isOn

        // Load tooltips state
        let tooltipsEnabled = UserDefaults.standard.bool(forKey: UserDefaultsKeys.tooltipsEnabled)
        tooltipsToggle.isOn = tooltipsEnabled
        collapseToggle.isOn = UserDefaults.standard.bool(forKey: UserDefaultsKeys.collapseFoldersAtLaunch)

        // Load swipe to switch state
        let swipeToSwitchEnabled = UserDefaults.standard.bool(forKey: UserDefaultsKeys.swipeToSwitchEnabled)
        swipeToSwitchToggle.isOn = swipeToSwitchEnabled

        // Apply mutual exclusion and enable states
        updateControlStates()
    }

    private func loadBrowsers() {
        browsers = BrowserManager.installedBrowsers()
        browserPopup.removeAllItems()
        if browserPopup.menu == nil {
            browserPopup.menu = NSMenu()
        }

        for browser in browsers {
            let item = NSMenuItem(title: browser.name, action: nil, keyEquivalent: "")
            item.representedObject = browser.bundleId
            if let icon = browser.icon {
                icon.size = NSSize(width: 16, height: 16)
                item.image = icon
            }
            browserPopup.menu?.addItem(item)
        }

        let defaultId = BrowserManager.resolveDefaultBrowserBundleId()
        if let defaultId, let index = browsers.firstIndex(where: { $0.bundleId == defaultId }) {
            browserPopup.selectItem(at: index)
        } else if !browsers.isEmpty {
            browserPopup.selectItem(at: 0)
            UserDefaults.standard.set(browsers[0].bundleId, forKey: UserDefaultsKeys.defaultBrowserBundleId)
        }

        // Update the title color after selection
        updateBrowserPopupAppearance()
    }

    private func updateBrowserPopupAppearance() {
        updateAppearance(of: browserPopup)
    }

    private func updateAppearance(of popup: NSPopUpButton) {
        let attributes: [NSAttributedString.Key: Any] = [
            .foregroundColor: regularTextColor,
            .font: NSFont.systemFont(ofSize: 13)
        ]

        if let title = popup.titleOfSelectedItem {
            popup.attributedTitle = NSAttributedString(string: title, attributes: attributes)
        }
    }

    private func updatePermissionStatus() {
        let hasPermission = WindowAttachmentService.shared.checkAccessibilityPermissions()

        if hasPermission {
            permissionStatusLabel.stringValue = tr("輔助使用權限：✓ 已允許", "Accessibility: ✓ Allowed")
            // Use a darker green for better readability
            permissionStatusLabel.textColor = NSColor(calibratedRed: 0.13, green: 0.67, blue: 0.29, alpha: 1.0)
            openSettingsButton.setRowHidden(true)
        } else {
            permissionStatusLabel.stringValue = tr("輔助使用權限：✗ 未允許", "Accessibility: ✗ Not allowed")
            // Use a darker red for better readability
            permissionStatusLabel.textColor = NSColor(calibratedRed: 0.85, green: 0.23, blue: 0.23, alpha: 1.0)
            openSettingsButton.setRowHidden(false)
        }
    }

    private func updateControlStates() {
        let alwaysOnTopEnabled = alwaysOnTopToggle.isOn
        let attachmentEnabled = attachSidebarToggle.isOn

        // Determine if sidebar position should be visible
        let shouldShowSidebarPosition = !alwaysOnTopEnabled && attachmentEnabled

        // Mutual exclusion
        if alwaysOnTopEnabled {
            attachSidebarToggle.isEnabled = false
        } else {
            attachSidebarToggle.isEnabled = true
        }

        if attachmentEnabled {
            alwaysOnTopToggle.isEnabled = false
        } else {
            alwaysOnTopToggle.isEnabled = true
        }

        // Update visibility and layout constraints
        sidebarPositionSelector.setRowHidden(!shouldShowSidebarPosition)

    }

    // MARK: - Actions

    @objc private func alwaysOnTopChanged() {
        let enabled = alwaysOnTopToggle.isOn

        // If enabling, disable attachment first
        if enabled && attachSidebarToggle.isOn {
            attachSidebarToggle.isOn = false
            UserDefaults.standard.set(false, forKey: UserDefaultsKeys.sidebarAttachmentEnabled)

            // Notify to disable attachment
            NotificationCenter.default.post(name: .attachmentSettingChanged, object: nil, userInfo: ["enabled": false])
        }

        UserDefaults.standard.set(enabled, forKey: UserDefaultsKeys.alwaysOnTopEnabled)

        // Notify to apply always on top
        NotificationCenter.default.post(name: .alwaysOnTopSettingChanged, object: nil, userInfo: ["enabled": enabled])

        updateControlStates()
    }

    @objc private func attachSidebarChanged() {
        let enabled = attachSidebarToggle.isOn

        // Check permissions
        if enabled && !WindowAttachmentService.shared.checkAccessibilityPermissions() {
            let alert = NSAlert()
            alert.messageText = tr("需要輔助使用權限", "Accessibility permission needed")
            alert.informativeText = tr("Markway 需要輔助使用權限才能貼齊視窗，請在「系統設定」中允許。", "Markway needs the Accessibility permission to attach to windows. Allow it in System Settings.")
            alert.alertStyle = .warning
            alert.addButton(withTitle: tr("好", "OK"))
            alert.runModal()

            attachSidebarToggle.isOn = false
            return
        }

        // If enabling, disable always on top first
        if enabled && alwaysOnTopToggle.isOn {
            alwaysOnTopToggle.isOn = false
            UserDefaults.standard.set(false, forKey: UserDefaultsKeys.alwaysOnTopEnabled)

            // Notify to disable always on top
            NotificationCenter.default.post(name: .alwaysOnTopSettingChanged, object: nil, userInfo: ["enabled": false])
        }

        UserDefaults.standard.set(enabled, forKey: UserDefaultsKeys.sidebarAttachmentEnabled)

        // Get current position
        let position = sidebarPositionSelector.selectedPosition ?? "right"

        // Notify to enable/disable attachment
        NotificationCenter.default.post(
            name: .attachmentSettingChanged,
            object: nil,
            userInfo: ["enabled": enabled, "position": position]
        )

        updateControlStates()
    }

    @objc private func sidebarPositionChanged() {
        guard let position = sidebarPositionSelector.selectedPosition else { return }

        UserDefaults.standard.set(position, forKey: UserDefaultsKeys.sidebarPosition)

        // If attachment is currently enabled, notify to update position
        if attachSidebarToggle.isOn {
            NotificationCenter.default.post(
                name: .sidebarPositionChanged,
                object: nil,
                userInfo: ["position": position]
            )
        }
    }

    @objc private func openCleanup() {
        NSApp.sendAction(#selector(AppDelegate.openCleanup), to: nil, from: self)
    }

    @objc private func loginChanged() {
        do {
            try LoginItem.set(loginToggle.isOn)
        } catch where !LoginItem.needsApproval {
            let alert = NSAlert()
            alert.messageText = tr("無法變更登入時自動啟動", "Could not change opening at login")
            alert.informativeText = tr("請先把 Markway 移到「應用程式」資料夾再試一次。\n\(error.localizedDescription)", "Move Markway to the Applications folder and try again.\n\(error.localizedDescription)")
            alert.runModal()
        } catch {}
        if loginToggle.isOn, LoginItem.needsApproval { SMAppService.openSystemSettingsLoginItems() }
        loginToggle.isOn = LoginItem.isOn
    }

    @objc private func collapseChanged() {
        UserDefaults.standard.set(collapseToggle.isOn, forKey: UserDefaultsKeys.collapseFoldersAtLaunch)
    }

    @objc private func tooltipsChanged() {
        let enabled = tooltipsToggle.isOn
        UserDefaults.standard.set(enabled, forKey: UserDefaultsKeys.tooltipsEnabled)
        NotificationCenter.default.post(name: .tooltipsSettingChanged, object: nil)
    }

    @objc private func swipeToSwitchChanged() {
        let enabled = swipeToSwitchToggle.isOn
        UserDefaults.standard.set(enabled, forKey: UserDefaultsKeys.swipeToSwitchEnabled)
        NotificationCenter.default.post(name: .swipeToSwitchSettingChanged, object: nil)
    }

    @objc private func browserChanged() {
        if let bundleId = browserPopup.selectedItem?.representedObject as? String {
            UserDefaults.standard.set(bundleId, forKey: UserDefaultsKeys.defaultBrowserBundleId)

            // Update appearance after change
            updateBrowserPopupAppearance()

            // Refresh workspace list so profile icons reflect the new browser
            reloadWorkspaces()

            // Notify about browser change
            NotificationCenter.default.post(
                name: .defaultBrowserChanged,
                object: nil,
                userInfo: ["bundleId": bundleId]
            )
        }
    }

    @objc private func openAccessibilitySettings() {
        WindowAttachmentService.shared.requestAccessibilityPermissions()

        let alert = NSAlert()
        alert.messageText = tr("允許輔助使用權限", "Allow Accessibility access")
        alert.informativeText = tr("請到「系統設定」>「隱私權與安全性」>「輔助使用」允許 Markway，再回到這個視窗。", "Allow Markway in System Settings > Privacy & Security > Accessibility, then come back to this window.")
        alert.alertStyle = .informational
        alert.addButton(withTitle: tr("好", "OK"))
        alert.runModal()
    }

    @objc private func refreshPermissionStatus() {
        updatePermissionStatus()
    }


    @objc private func exportHTML() {
        guard let appModel else { return }
        let menu = NSMenu()
        menu.addItem(ActionMenuItem(title: tr("所有工作區", "All Workspaces")) { [weak self] in
            self?.showExportStatus(ExportPanel.exportHTML(appModel.workspacesAndShared))
        })
        menu.addItem(.separator())
        for workspace in appModel.workspacesAndShared {
            menu.addItem(ActionMenuItem(title: workspace.name) { [weak self] in
                self?.showExportStatus(ExportPanel.exportHTML([workspace]))
            })
        }
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: exportButton.bounds.maxY), in: exportButton)
    }

    @objc private func saveBackup() {
        guard let appModel else { return }
        showExportStatus(ExportPanel.saveBackup(of: appModel))
    }

    @objc private func restoreBackup() {
        guard let appModel else { return }
        let wasSyncing = sync?.isOn == true
        showExportStatus(ExportPanel.restoreBackup(into: appModel))
        if wasSyncing, sync?.isOn == false {
            exportStatusLabel.stringValue += "\n" + tr("這台 Mac 已停止同步，其他 Mac 不受影響。", "This Mac stopped syncing. Other Macs are not affected.")
        }
        reloadWorkspaces()
    }

    private func showExportStatus(_ message: String?) {
        if let message { exportStatusLabel.stringValue = message }
    }

    @objc private func checkForUpdates() {
        updater?.checkForUpdates()
    }

    @objc private func importFromArc() {
        // Guard against concurrent imports
        if importButton.isLoading || chromeImportButton.isLoading {
            return
        }

        // Construct default Arc path
        let arcPath = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Arc/StorableSidebar.json")

        // Check if file exists
        guard FileManager.default.fileExists(atPath: arcPath.path) else {
            showImportStatus(tr("找不到 Arc 瀏覽器或書籤，請確認已安裝 Arc 並有書籤。", "Arc or its bookmarks were not found. Check that Arc is installed and has bookmarks."), isError: true)
            return
        }

        // Import directly
        Task { @MainActor [weak self] in
            await self?.handleArcImport(fileURL: arcPath)
        }
    }

    @objc private func importFromInstalledBrowser() {
        let menu = BrowserMenu.importSources { [weak self] target, title, directory in
            self?.importBookmarks(from: directory, title: title, target: target)
        }
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: browserImportButton.bounds.maxY), in: browserImportButton)
    }

    private func importBookmarks(from directory: URL, title: String, target: BrowserTarget) {
        do {
            let count = try appModel?.importBookmarks(from: directory, title: title, target: target) ?? 0
            guard count > 0 else {
                showImportStatus(tr("「\(title)」裡沒有書籤。", "There are no bookmarks in \(title)."), isError: true)
                return
            }
            // Keep showing Settings, like the other imports, so the result is visible.
            reloadWorkspaces()
            showImportStatus(tr("已匯入 \(count) 個連結到工作區「\(title)」。", "Imported " + plural(count, "link") + " into the workspace “\(title)”."), isError: false)
        } catch {
            showImportStatus(tr("無法讀取書籤：\(error.localizedDescription)", "Could not read the bookmarks: \(error.localizedDescription)"), isError: true)
        }
    }

    @objc private func importFromChrome() {
        // Guard against concurrent imports
        if importButton.isLoading || chromeImportButton.isLoading {
            return
        }

        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.html]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.message = tr("選擇匯出的書籤 HTML 檔", "Choose an exported bookmarks HTML file")

        panel.begin { [weak self] response in
            guard response == .OK, let fileURL = panel.url else { return }
            Task { @MainActor [weak self] in
                await self?.handleChromeImport(fileURL: fileURL)
            }
        }
    }

    private func handleChromeImport(fileURL: URL) async {
        // Show loading state
        chromeImportButton.setLoading(true)
        showImportStatus(tr("正在匯入書籤…", "Importing bookmarks…"), isError: false)

        // Perform import
        let result = await ChromeImportService.shared.importFromChrome(fileURL: fileURL)

        // Hide loading state
        chromeImportButton.setLoading(false)

        switch result {
        case .success(let importResult):
            // Apply to AppModel
            applyChromeImport(importResult)

            // Show success message
            let message = tr("匯入完成：", "Import complete:")
                + "\n• " + tr("\(importResult.linksImported) 個連結", plural(importResult.linksImported, "link"))
                + "\n• " + tr("\(importResult.foldersImported) 個資料夾", plural(importResult.foldersImported, "folder"))
            showImportStatus(message, isError: false)

            // Hide message after 5 seconds
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
                self?.hideImportStatus()
            }

        case .failure(let error):
            showImportStatus(error.localizedDescription, isError: true)
        }
    }

    private func applyChromeImport(_ result: ChromeImportResult) {
        guard let appModel = appModel else { return }

        appModel.createWorkspace(name: result.workspace.name, colorId: result.workspace.colorId,
                                 items: result.workspace.nodes, browserBundleId: nil, profile: nil)

        // Don't call selectWorkspace — it sets isSettingsSelected=false and navigates away.
        // The new workspace is already selected; when the user leaves settings they'll see it.

        // Reload the workspace list
        reloadWorkspaces()
    }

    @objc private func openChromeExportInstructions() {
        if let url = URL(string: "https://geek-1001.github.io/arcmark/import-bookmarks") {
            NSWorkspace.shared.open(url)
        }
    }

    private func handleArcImport(fileURL: URL) async {
        // Show loading state
        importButton.setLoading(true)
        showImportStatus(tr("正在從 Arc 匯入…", "Importing from Arc…"), isError: false)

        // Perform import
        let result = await ArcImportService.shared.importFromArc(fileURL: fileURL)

        // Hide loading state
        importButton.setLoading(false)

        switch result {
        case .success(let importResult):
            // Apply to AppModel
            appModel?.asOneChange(tr("匯入", "Import")) { applyImport(importResult) }

            // Show success message
            let message = tr("匯入完成：", "Import complete:")
                + "\n• " + tr("\(importResult.workspacesCreated) 個工作區", plural(importResult.workspacesCreated, "workspace"))
                + "\n• " + tr("\(importResult.linksImported) 個連結", plural(importResult.linksImported, "link"))
                + "\n• " + tr("\(importResult.foldersImported) 個資料夾", plural(importResult.foldersImported, "folder"))
            showImportStatus(message, isError: false)

            // Hide message after 5 seconds
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
                self?.hideImportStatus()
            }

        case .failure(let error):
            showImportStatus(error.localizedDescription, isError: true)
        }
    }

    private func applyImport(_ result: ArcImportResult) {
        guard let appModel = appModel else { return }

        // Remember the currently selected workspace
        let previousWorkspaceId = appModel.state.selectedWorkspaceId

        for workspace in result.workspaces {
            // Create the workspace using AppModel's method
            _ = appModel.createWorkspace(name: workspace.name, colorId: workspace.colorId)

            // The workspace is now selected, add all nodes to it
            for node in workspace.nodes {
                addNodeToWorkspace(node, parentId: nil, appModel: appModel)
            }
        }

        // Restore the previously selected workspace
        if let previousWorkspaceId = previousWorkspaceId {
            appModel.selectWorkspace(id: previousWorkspaceId)
        }

        // Reload the workspace list to reflect the newly imported workspaces
        reloadWorkspaces()
    }

    private func addNodeToWorkspace(_ node: Node, parentId: UUID?, appModel: AppModel) {
        switch node {
        case .link(let link):
            appModel.addLink(urlString: link.url, title: link.title, parentId: parentId)
        case .note:
            break
        case .folder(let folder):
            let folderId = appModel.addFolder(name: folder.name, parentId: parentId, isExpanded: false)
            // Recursively add children
            for child in folder.children {
                addNodeToWorkspace(child, parentId: folderId, appModel: appModel)
            }
        }
    }

    private func showImportStatus(_ message: String, isError: Bool) {
        importStatusLabel.stringValue = message
        importStatusLabel.textColor = isError ? NSColor.systemRed : regularTextColor
        importStatusLabel.isHidden = false
    }

    private func hideImportStatus() {
        importStatusLabel.isHidden = true
    }

    // MARK: - Workspace Management

    private func reloadWorkspaces() {
        guard let appModel = appModel else { return }

        // Update collection view height based on workspace count
        let metrics = ListMetrics()
        let rowCount = appModel.workspaces.count
        let totalHeight = CGFloat(rowCount) * metrics.rowHeight + CGFloat(rowCount - 1) * metrics.verticalGap
        workspaceCollectionViewHeightConstraint?.constant = totalHeight

        // Invalidate layout before reloading to ensure proper sizing
        workspaceCollectionView.collectionViewLayout?.invalidateLayout()

        workspaceCollectionView.reloadData()
    }

    private func handleWorkspaceDelete(id: UUID) {
        guard let appModel = appModel else { return }

        // Check if only one workspace
        if appModel.workspaces.count <= 1 {
            return
        }

        // Show confirmation alert
        let alert = NSAlert()
        alert.messageText = tr("要刪除工作區嗎？", "Delete this workspace?")
        alert.informativeText = tr("確定要刪除這個工作區嗎？裡面所有的連結和資料夾都會刪除，可以按 ⌘Z 還原。", "All links and folders in it are deleted. You can undo this with ⌘Z.")
        alert.alertStyle = .informational
        alert.addButton(withTitle: tr("取消", "Cancel"))
        alert.addButton(withTitle: tr("刪除", "Delete"))

        // Make Delete button destructive
        if let deleteButton = alert.buttons.last {
            deleteButton.hasDestructiveAction = true
        }

        alert.beginSheetModal(for: view.window!) { response in
            if response == .alertSecondButtonReturn {
                appModel.deleteWorkspace(id: id)
                self.reloadWorkspaces()
            }
        }
    }

    private func handleWorkspaceRename(id: UUID, newName: String) {
        guard let appModel = appModel else { return }
        appModel.renameWorkspace(id: id, newName: newName)
        reloadWorkspaces()
    }

    @objc private func handleWorkspaceRightClick(_ sender: NSMenuItem) {
        guard let workspaceId = sender.representedObject as? UUID else { return }
        contextWorkspaceId = workspaceId
    }

    private func showWorkspaceContextMenu(for workspaceId: UUID, at event: NSEvent) {
        guard let appModel = appModel else { return }
        guard let workspace = appModel.workspaces.first(where: { $0.id == workspaceId }) else { return }

        contextWorkspaceId = workspaceId

        let menu = NSMenu()

        // Rename option
        let renameItem = NSMenuItem(title: tr("重新命名工作區…", "Rename Workspace…"), action: #selector(beginInlineRenameForContextWorkspace), keyEquivalent: "")
        renameItem.target = self
        menu.addItem(renameItem)

        // Change Color submenu
        let colorSubmenu = NSMenu()
        for colorId in WorkspaceColorId.allCases {
            let item = NSMenuItem(title: colorId.name, action: #selector(changeWorkspaceColor(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = colorId

            // Add checkmark if current color
            if workspace.colorId == colorId {
                item.state = .on
            }

            // Add color indicator
            let colorCircle = NSImage(size: NSSize(width: 12, height: 12), flipped: false) { rect in
                colorId.color.setFill()
                let path = NSBezierPath(ovalIn: rect)
                path.fill()
                return true
            }
            item.image = colorCircle

            colorSubmenu.addItem(item)
        }

        let colorItem = NSMenuItem(title: tr("變更顏色", "Change Color"), action: nil, keyEquivalent: "")
        colorItem.submenu = colorSubmenu
        menu.addItem(colorItem)

        let browserItem = NSMenuItem(title: tr("連結開啟方式", "Open Links With"), action: nil, keyEquivalent: "")
        browserItem.submenu = browserMenu(for: workspace)
        menu.addItem(browserItem)

        // Delete option
        menu.addItem(.separator())
        let deleteItem = NSMenuItem(title: tr("刪除工作區…", "Delete Workspace…"), action: #selector(deleteContextWorkspace), keyEquivalent: "")
        deleteItem.target = self
        deleteItem.isEnabled = appModel.workspaces.count > 1
        menu.addItem(deleteItem)

        NSMenu.popUpContextMenu(menu, with: event, for: workspaceCollectionView)
    }

    @objc private func beginInlineRenameForContextWorkspace() {
        guard let workspaceId = contextWorkspaceId else { return }
        guard let appModel = appModel else { return }
        guard let index = appModel.workspaces.firstIndex(where: { $0.id == workspaceId }) else { return }

        inlineRenameWorkspaceId = workspaceId

        DispatchQueue.main.async {
            let indexPath = IndexPath(item: index, section: 0)
            if let item = self.workspaceCollectionView.item(at: indexPath) as? WorkspaceCollectionViewItem {
                item.beginInlineRename()
            }
        }
    }

    @objc private func changeWorkspaceColor(_ sender: NSMenuItem) {
        guard let workspaceId = contextWorkspaceId else { return }
        guard let colorId = sender.representedObject as? WorkspaceColorId else { return }
        guard let appModel = appModel else { return }

        appModel.updateWorkspaceColor(id: workspaceId, colorId: colorId)
        reloadWorkspaces()
    }

    @objc private func deleteContextWorkspace() {
        guard let workspaceId = contextWorkspaceId else { return }
        handleWorkspaceDelete(id: workspaceId)
    }

    private func browserMenu(for workspace: Workspace) -> NSMenu {
        BrowserMenu.forWorkspace(workspace) { [weak self] target in
            self?.appModel?.setWorkspaceBrowser(id: workspace.id, bundleId: target?.bundleId, profile: target?.profile)
            self?.reloadWorkspaces()
        }
    }

    private func handleWorkspaceProfile(id: UUID) {
        guard let workspace = appModel?.workspaces.first(where: { $0.id == id }) else { return }
        browserMenu(for: workspace).popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }

    @objc private func handleWorkspaceScrollBoundsChanged() {
        for item in workspaceCollectionView.visibleItems() {
            (item as? WorkspaceCollectionViewItem)?.refreshHoverState()
        }
    }
}

// MARK: - NSCollectionViewDataSource

extension SettingsContentViewController: NSCollectionViewDataSource {
    func collectionView(_ collectionView: NSCollectionView, numberOfItemsInSection section: Int) -> Int {
        return appModel?.workspaces.count ?? 0
    }

    func collectionView(_ collectionView: NSCollectionView, itemForRepresentedObjectAt indexPath: IndexPath) -> NSCollectionViewItem {
        guard let appModel = appModel else {
            return NSCollectionViewItem()
        }

        let item = collectionView.makeItem(
            withIdentifier: NSUserInterfaceItemIdentifier("WorkspaceItem"),
            for: indexPath
        ) as! WorkspaceCollectionViewItem

        let workspace = appModel.workspaces[indexPath.item]
        let canDelete = appModel.workspaces.count > 1

        item.configure(
            workspace: workspace,
            canDelete: canDelete,
            onDelete: { [weak self] id in
                self?.handleWorkspaceDelete(id: id)
            },
            onRenameCommit: { [weak self] id, newName in
                self?.handleWorkspaceRename(id: id, newName: newName)
            },
            onProfile: { [weak self] id in
                self?.handleWorkspaceProfile(id: id)
            }
        )

        return item
    }
}


// MARK: - NSCollectionViewDelegate

extension SettingsContentViewController: NSCollectionViewDelegate, NSCollectionViewDelegateFlowLayout {
    func collectionView(_ collectionView: NSCollectionView, canDragItemsAt indexPaths: Set<IndexPath>, with event: NSEvent) -> Bool {
        return true
    }

    func collectionView(_ collectionView: NSCollectionView, pasteboardWriterForItemAt indexPath: IndexPath) -> NSPasteboardWriting? {
        guard let appModel = appModel else {
            return nil
        }
        let workspace = appModel.workspaces[indexPath.item]

        let pasteboardItem = NSPasteboardItem()
        pasteboardItem.setString(workspace.id.uuidString, forType: workspacePasteboardType)
        return pasteboardItem
    }

    func collectionView(_ collectionView: NSCollectionView, validateDrop draggingInfo: NSDraggingInfo, proposedIndexPath proposedDropIndexPath: AutoreleasingUnsafeMutablePointer<NSIndexPath>, dropOperation proposedDropOperation: UnsafeMutablePointer<NSCollectionView.DropOperation>) -> NSDragOperation {
        // Only allow drop before items (for reordering)
        proposedDropOperation.pointee = .before

        // Show drop indicator
        let indexPath = proposedDropIndexPath.pointee as IndexPath
        let metrics = ListMetrics()

        if indexPath.item == 0 {
            // Drop at the beginning
            let indicatorFrame = CGRect(
                x: 0,
                y: 0,
                width: collectionView.bounds.width,
                height: 2
            )
            workspaceDropIndicator.showLine(in: indicatorFrame)
        } else if indexPath.item < (appModel?.workspaces.count ?? 0) {
            // Drop between items
            let y = CGFloat(indexPath.item) * (metrics.rowHeight + metrics.verticalGap) - metrics.verticalGap / 2
            let indicatorFrame = CGRect(
                x: 0,
                y: y,
                width: collectionView.bounds.width,
                height: 2
            )
            workspaceDropIndicator.showLine(in: indicatorFrame)
        } else {
            // Drop at the end
            let count = appModel?.workspaces.count ?? 0
            let y = CGFloat(count) * (metrics.rowHeight + metrics.verticalGap) - metrics.verticalGap / 2
            let indicatorFrame = CGRect(
                x: 0,
                y: y,
                width: collectionView.bounds.width,
                height: 2
            )
            workspaceDropIndicator.showLine(in: indicatorFrame)
        }

        return .move
    }

    func collectionView(_ collectionView: NSCollectionView, acceptDrop draggingInfo: NSDraggingInfo, indexPath: IndexPath, dropOperation: NSCollectionView.DropOperation) -> Bool {
        // Hide drop indicator
        workspaceDropIndicator.hide()

        guard let appModel = appModel else {
            return false
        }
        guard let pasteboardItem = draggingInfo.draggingPasteboard.pasteboardItems?.first else {
            return false
        }
        guard let uuidString = pasteboardItem.string(forType: workspacePasteboardType) else {
            return false
        }
        guard let workspaceId = UUID(uuidString: uuidString) else {
            return false
        }
        guard let currentIndex = appModel.workspaces.firstIndex(where: { $0.id == workspaceId }) else {
            return false
        }

        var targetIndex = indexPath.item

        // Adjust target index if dragging within the same list
        if currentIndex < targetIndex {
            targetIndex -= 1
        }

        // Perform the reorder
        appModel.reorderWorkspace(id: workspaceId, toIndex: targetIndex)
        reloadWorkspaces()

        return true
    }

    func collectionView(_ collectionView: NSCollectionView, draggingSession session: NSDraggingSession, endedAt screenPoint: NSPoint, dragOperation operation: NSDragOperation) {
        // Hide drop indicator when drag ends
        workspaceDropIndicator.hide()
    }
}




