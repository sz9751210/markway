import AppKit

@MainActor
public final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, WindowAttachmentServiceDelegate, GlobalHotkeyServiceDelegate, NSMenuItemValidation {
    public override init() {
        super.init()
    }
    /// Called once at launch. Returns `nil` when this build cannot update itself.
    public var makeUpdater: (() -> AppUpdater?)?
    private var updater: AppUpdater?
    private var window: NSWindow?
    private var mainViewController: MainViewController?
    private var appearanceObservation: NSKeyValueObservation?
    private var preferencesWindowController: PreferencesWindowController?
    private var alwaysOnTopMenuItem: NSMenuItem?
    private var noteServer: NoteServer?
    private var scheduler: SchedulerService?
    private var tutorial: TutorialWindowController?
    private var searchPanel: SearchPanelController?
    private var cleanup: CleanupWindowController?
    private var capturePanel: CapturePanelController?
    private var sync: SyncService?
    private var agentEndpointFileURL: URL?

    // Attachment state
    private var isAttachmentMode: Bool = false
    private var lastManualFrame: NSRect?

    // Shortcut toggle state
    private var isUserHidden: Bool = false

    public func applicationDidFinishLaunching(_ notification: Notification) {
        let openedAtLogin = LoginItem.openedThisLaunch
        UserDefaults.standard.register(defaults: [UserDefaultsKeys.tooltipsEnabled: true, UserDefaultsKeys.collapseFoldersAtLaunch: true])


        updater = makeUpdater?()
        setupMenus()

        let model = AppModel()
        // Only once, so the samples do not come back after being deleted.
        if !UserDefaults.standard.bool(forKey: UserDefaultsKeys.samplesOffered) {
            model.addSamplesIfUntouched()
            UserDefaults.standard.set(true, forKey: UserDefaultsKeys.samplesOffered)
        }
        if UserDefaults.standard.bool(forKey: UserDefaultsKeys.collapseFoldersAtLaunch) {
            model.setAllFoldersExpanded(false, everywhere: true)
        }
        Palette.isDark = Self.isDarkAppearance
        let mainViewController = MainViewController(model: model)
        mainViewController.updater = updater
        self.mainViewController = mainViewController

        let noteServer = NoteServer(model: model)
        noteServer.start()
        mainViewController.noteServer = noteServer
        self.noteServer = noteServer
        publishAgentEndpoint(noteServer: noteServer)

        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: LayoutConstants.defaultWindowSize),
            styleMask: [.titled, .closable, .resizable, .miniaturizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "Markway"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.isOpaque = false
        window.isReleasedWhenClosed = false
        window.backgroundColor = model.currentWorkspace.colorId.windowColor
        window.minSize = NSSize(width: 280, height: 420)
        window.maxSize = Self.unlimitedSize
        window.collectionBehavior = [.moveToActiveSpace]
        window.contentViewController = mainViewController

        // Restore saved frame AFTER content view controller is set
        let restoredFrame = applySavedWindowFrame(to: window)
        if !restoredFrame {
            // Setting the content view controller shrinks the window to its minimum.
            window.setContentSize(defaultWindowSize)
            window.center()
        }
        enlargeOldFrameOnce(window)
        ensureWindowVisible(window)
        window.delegate = self
        // At login it stays out of the way; the shortcuts work and the Dock icon opens it.
        isUserHidden = openedAtLogin
        if !openedAtLogin {
            window.makeKeyAndOrderFront(nil)
            window.orderFrontRegardless()
        }

        self.window = window
        applyAlwaysOnTopFromDefaults()
        setupAttachmentService()
        setupGlobalHotkey()
        setupSwipeGesture()
        observeBrowserChanges()
        appearanceObservation = NSApp.observe(\.effectiveAppearance) { [weak self] _, _ in
            DispatchQueue.main.async { [weak self] in self?.applyAppearance() }
        }
        setupScheduler(model: model)
        let sync = SyncService(model: model)
        sync.isBusy = { [weak self] in self?.mainViewController?.isEditingOtherText == true }
        self.sync = sync
        mainViewController.sync = sync
        sync.run()
        guard !openedAtLogin else { return }
        NSApp.activate(ignoringOtherApps: true)
        if TutorialWindowController.shouldShowAtLaunch {
            showTutorial()
        } else if !model.state.isSettingsSelected {
            mainViewController.focusSearch()
        }
    }

    private static var isDarkAppearance: Bool {
        NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
    }

    /// Views take their colors when they are made, so switching between light and dark makes them anew.
    private func applyAppearance() {
        guard Palette.isDark != Self.isDarkAppearance else { return }
        Palette.isDark = Self.isDarkAppearance
        rebuildMainView()
    }

    /// Texts are also set when views are made, so another language needs everything anew.
    @objc private func handleLanguageChanged() {
        // Later, because the menu that was used belongs to a view that is about to go.
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            setupMenus()
            alwaysOnTopMenuItem?.state = UserDefaults.standard.bool(forKey: UserDefaultsKeys.alwaysOnTopEnabled) ? .on : .off
            searchPanel?.close()
            searchPanel = nil
            capturePanel?.close()
            capturePanel = nil
            cleanup?.close()
            cleanup = nil
            mainViewController?.model.languageChanged()
            rebuildMainView()
        }
    }

    private func rebuildMainView() {
        guard let window, let old = mainViewController else { return }
        let frame = window.frame
        let controller = MainViewController(model: old.model)
        controller.updater = updater
        controller.sync = sync
        controller.noteServer = noteServer
        mainViewController = controller
        window.contentViewController = controller
        window.setFrame(frame, display: true)
        syncSchedulerOnChange(of: controller.model)
        setupSwipeGesture()
        if tutorial?.window?.isVisible == true {
            tutorial?.close()
            tutorial = nil
            showTutorial()
        } else {
            tutorial = nil
        }
    }

    @objc private func focusSearch() {
        showMainWindow()
        mainViewController?.focusSearch()
    }

    @objc private func showTutorial() {
        guard let model = mainViewController?.model else { return }
        let tutorial = tutorial ?? TutorialWindowController(model: model)
        self.tutorial = tutorial
        tutorial.show(beside: window)
    }

    /// The main view sets `onChange` when it loads, so this has to follow each time it is made.
    private func syncSchedulerOnChange(of model: AppModel) {
        let updateViews = model.onChange
        model.onChange = { [weak self, weak scheduler, weak model] in
            updateViews?()
            self?.cleanup?.modelChanged()
            guard let scheduler, let model else { return }
            scheduler.sync(with: model.allScheduledLinks())
        }
    }

    private func setupScheduler(model: AppModel) {
        let scheduler = SchedulerService()
        self.scheduler = scheduler

        scheduler.onFire = { [weak model] ref in
            guard let model else { return }
            if let url = URL(string: ref.url) {
                BrowserManager.open(url: url, in: BrowserManager.target(for: model.openingWorkspace(forNodeId: ref.linkId)))
            }
            model.cancelSchedule(id: ref.linkId)
        }

        syncSchedulerOnChange(of: model)
        scheduler.sync(with: model.allScheduledLinks())

        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(handleSchedulerWakeOrActivate),
            name: NSWorkspace.didWakeNotification,
            object: nil
        )

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleSchedulerWakeOrActivate),
            name: NSApplication.didBecomeActiveNotification,
            object: nil
        )
    }

    @objc private func handleSchedulerWakeOrActivate() {
        sync?.syncNow()
        guard let scheduler, let model = mainViewController?.model else { return }
        scheduler.sync(with: model.allScheduledLinks())
    }

    public func applicationWillTerminate(_ notification: Notification) {
        if let window, !isAttachmentMode {
            saveWindowFrame(window)
        }
        sync?.finishBeforeQuitting()
        noteServer?.stop()
        if let agentEndpointFileURL {
            try? FileManager.default.removeItem(at: agentEndpointFileURL)
        }
    }

    private func publishAgentEndpoint(noteServer: NoteServer) {
        let url = DataStore().agentEndpointFileURL()
        agentEndpointFileURL = url
        try? FileManager.default.removeItem(at: url)

        Task { @MainActor [weak noteServer] in
            for _ in 0..<200 {
                if let port = noteServer?.port, port > 0 {
                    let payload: [String: Any] = [
                        "port": Int(port),
                        "host": "127.0.0.1",
                        "schemaVersion": 1
                    ]
                    if let data = try? JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted]) {
                        try? data.write(to: url, options: [.atomic])
                    }
                    return
                }
                try? await Task.sleep(nanoseconds: 50_000_000)
            }
        }
    }

    private static let unlimitedSize = NSSize(width: 10000, height: 10000)

    /// The default size, or less on a small screen.
    private var defaultWindowSize: NSSize {
        let preferred = LayoutConstants.defaultWindowSize
        guard let screen = NSScreen.main?.visibleFrame.size else { return preferred }
        return NSSize(width: min(preferred.width, screen.width), height: min(preferred.height, screen.height))
    }

    /// Earlier versions kept the window narrow, so a size saved by them is enlarged once.
    private func enlargeOldFrameOnce(_ window: NSWindow) {
        guard !UserDefaults.standard.bool(forKey: UserDefaultsKeys.largerWindowApplied) else { return }
        UserDefaults.standard.set(true, forKey: UserDefaultsKeys.largerWindowApplied)
        guard window.frame.width < LayoutConstants.wideLayoutWidth else { return }
        let old = window.frame
        var frame = NSRect(origin: old.origin, size: defaultWindowSize)
        frame.size.height = max(frame.height, old.height)
        frame.origin.y = old.maxY - frame.height
        if let screen = (NSScreen.screens.first { $0.frame.intersects(old) } ?? NSScreen.main)?.visibleFrame {
            frame.size.height = min(frame.height, screen.height)
            frame.origin.x = max(screen.minX, min(old.minX, screen.maxX - frame.width))
            frame.origin.y = max(screen.minY, min(frame.minY, screen.maxY - frame.height))
        }
        window.setFrame(frame, display: false)
    }

    public func windowDidResize(_ notification: Notification) {
        guard !isAttachmentMode,
              let window = notification.object as? NSWindow else { return }
        saveWindowFrame(window)
    }

    private func ensureWindowVisible(_ window: NSWindow) {
        guard let screenFrame = NSScreen.main?.visibleFrame else { return }
        if screenFrame.intersects(window.frame) { return }

        let origin = NSPoint(
            x: screenFrame.midX - window.frame.width / 2,
            y: screenFrame.midY - window.frame.height / 2
        )
        window.setFrameOrigin(origin)
    }

    private func applySavedWindowFrame(to window: NSWindow) -> Bool {
        guard let frameString = UserDefaults.standard.string(forKey: UserDefaultsKeys.mainWindowSize) else {
            return false
        }
        let savedFrame = NSRectFromString(frameString)
        guard savedFrame.width > 0, savedFrame.height > 0 else { return false }

        let clampedWidth = min(max(savedFrame.width, window.minSize.width), window.maxSize.width)
        let clampedHeight = min(max(savedFrame.height, window.minSize.height), window.maxSize.height)
        var frame = savedFrame
        frame.size = NSSize(width: clampedWidth, height: clampedHeight)
        window.setFrame(frame, display: false)
        return true
    }

    private func saveWindowFrame(_ window: NSWindow) {
        guard !isAttachmentMode else { return }
        let frameString = NSStringFromRect(window.frame)
        UserDefaults.standard.set(frameString, forKey: UserDefaultsKeys.mainWindowSize)
    }

    private func setupMenus() {
        let mainMenu = NSMenu()

        let appMenuItem = NSMenuItem()
        mainMenu.addItem(appMenuItem)
        let appMenu = NSMenu()
        appMenuItem.submenu = appMenu
        appMenu.addItem(withTitle: tr("偏好設定…", "Settings…"), action: #selector(openPreferences), keyEquivalent: ",")
        if let updater {
            appMenu.addItem(ActionMenuItem(title: tr("檢查更新…", "Check for Updates…")) { updater.checkForUpdates() })
        }
        appMenu.addItem(NSMenuItem.separator())
        appMenu.addItem(withTitle: tr("結束 Markway", "Quit Markway"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        let fileMenuItem = NSMenuItem()
        mainMenu.addItem(fileMenuItem)
        let fileMenu = NSMenu(title: tr("檔案", "File"))
        fileMenuItem.submenu = fileMenu
        fileMenu.addItem(withTitle: tr("新增工作區…", "New Workspace…"), action: #selector(newWorkspace), keyEquivalent: "n")
        let templatesItem = NSMenuItem(title: tr("從範例新增工作區", "New Workspace from Example"), action: nil, keyEquivalent: "")
        let templatesMenu = NSMenu(title: templatesItem.title)
        for template in WorkspaceTemplate.allCases {
            templatesMenu.addItem(ActionMenuItem(title: template.title) { [weak self] in
                self?.showMainWindow()
                self?.mainViewController?.model.addWorkspace(from: template)
            })
        }
        templatesItem.submenu = templatesMenu
        fileMenu.addItem(templatesItem)
        let newFolderItem = NSMenuItem(title: tr("新增資料夾…", "New Folder…"), action: #selector(newFolder), keyEquivalent: "N")
        newFolderItem.keyEquivalentModifierMask = [.command, .shift]
        fileMenu.addItem(newFolderItem)
        fileMenu.addItem(.separator())
        fileMenu.addItem(withTitle: tr("整理書籤…", "Clean Up Bookmarks…"), action: #selector(openCleanup), keyEquivalent: "")

        let editMenuItem = NSMenuItem()
        mainMenu.addItem(editMenuItem)
        let editMenu = NSMenu(title: tr("編輯", "Edit"))
        editMenuItem.submenu = editMenu
        editMenu.addItem(withTitle: tr("還原", "Undo"), action: #selector(undoChange), keyEquivalent: "z")
        editMenu.addItem(withTitle: tr("重做", "Redo"), action: #selector(redoChange), keyEquivalent: "Z")
        editMenu.addItem(NSMenuItem.separator())
        editMenu.addItem(withTitle: tr("剪下", "Cut"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: tr("拷貝", "Copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: tr("貼上", "Paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: tr("全選", "Select All"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenu.addItem(NSMenuItem.separator())
        editMenu.addItem(withTitle: tr("搜尋", "Find"), action: #selector(focusSearch), keyEquivalent: "f")

        let windowMenuItem = NSMenuItem()
        mainMenu.addItem(windowMenuItem)
        let windowMenu = NSMenu(title: tr("視窗", "Window"))
        windowMenuItem.submenu = windowMenu
        let showWindowItem = NSMenuItem(title: tr("顯示 Markway", "Show Markway"), action: #selector(showMainWindow), keyEquivalent: "")
        showWindowItem.target = self
        windowMenu.addItem(showWindowItem)
        let alwaysOnTopItem = NSMenuItem(title: tr("視窗保持在最上層", "Keep Window on Top"), action: #selector(toggleAlwaysOnTop), keyEquivalent: "t")
        alwaysOnTopItem.keyEquivalentModifierMask = [.command, .option]
        windowMenu.addItem(alwaysOnTopItem)
        alwaysOnTopMenuItem = alwaysOnTopItem

        windowMenu.addItem(NSMenuItem.separator())

        let prevWorkspaceItem = NSMenuItem(
            title: tr("上一個工作區", "Previous Workspace"),
            action: #selector(navigateToPreviousWorkspace),
            keyEquivalent: String(Character(UnicodeScalar(NSLeftArrowFunctionKey)!))
        )
        prevWorkspaceItem.keyEquivalentModifierMask = [.command, .option]
        windowMenu.addItem(prevWorkspaceItem)

        let nextWorkspaceItem = NSMenuItem(
            title: tr("下一個工作區", "Next Workspace"),
            action: #selector(navigateToNextWorkspace),
            keyEquivalent: String(Character(UnicodeScalar(NSRightArrowFunctionKey)!))
        )
        nextWorkspaceItem.keyEquivalentModifierMask = [.command, .option]
        windowMenu.addItem(nextWorkspaceItem)
        windowMenu.addItem(withTitle: tr("快速切換工作區…", "Switch Workspace…"), action: #selector(quickSwitch), keyEquivalent: "k")
        windowMenu.addItem(withTitle: tr("全域搜尋視窗", "Search Window"), action: #selector(toggleSearchPanel), keyEquivalent: "")
        let jumpItem = NSMenuItem(title: tr("前往工作區", "Go to Workspace"), action: nil, keyEquivalent: "")
        let jumpMenu = NSMenu(title: tr("前往工作區", "Go to Workspace"))
        for number in 1...9 {
            // Titles are filled in by validateMenuItem.
            let item = NSMenuItem(title: tr("第 \(number) 個工作區", "Workspace \(number)"), action: #selector(jumpToWorkspace(_:)), keyEquivalent: "\(number)")
            item.tag = number
            jumpMenu.addItem(item)
        }
        jumpItem.submenu = jumpMenu
        windowMenu.addItem(jumpItem)

        windowMenu.addItem(NSMenuItem.separator())
        windowMenu.addItem(withTitle: tr("縮到最小", "Minimize"), action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowMenu.addItem(withTitle: tr("縮放", "Zoom"), action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")

        let helpMenuItem = NSMenuItem()
        mainMenu.addItem(helpMenuItem)
        let helpMenu = NSMenu(title: tr("說明", "Help"))
        helpMenuItem.submenu = helpMenu
        helpMenu.addItem(withTitle: tr("使用教學…", "Tutorial…"), action: #selector(showTutorial), keyEquivalent: "")

        NSApplication.shared.mainMenu = mainMenu
        // Last, because macOS adds the open windows to the end of the menu at once.
        NSApplication.shared.windowsMenu = windowMenu
    }

    private func applyAlwaysOnTopFromDefaults() {
        let enabled = UserDefaults.standard.bool(forKey: UserDefaultsKeys.alwaysOnTopEnabled)
        alwaysOnTopMenuItem?.state = enabled ? .on : .off
        window?.level = enabled ? .floating : .normal
    }

    public func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showMainWindow()
        return true
    }

    @objc private func showMainWindow() {
        guard let window else { return }
        isUserHidden = false
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc private func toggleAlwaysOnTop() {
        let enabled = !(UserDefaults.standard.bool(forKey: UserDefaultsKeys.alwaysOnTopEnabled))

        // Reset user-hidden state when toggling always on top
        if enabled {
            isUserHidden = false
        }

        // If enabling always on top, disable attachment first
        if enabled && isAttachmentMode {
            // Save current frame before disabling attachment
            if let window = window {
                lastManualFrame = window.frame
            }

            WindowAttachmentService.shared.disable()
            isAttachmentMode = false
            UserDefaults.standard.set(false, forKey: UserDefaultsKeys.sidebarAttachmentEnabled)
            updateWindowConstraints()
        }

        UserDefaults.standard.set(enabled, forKey: UserDefaultsKeys.alwaysOnTopEnabled)
        alwaysOnTopMenuItem?.state = enabled ? .on : .off
        window?.level = enabled ? .floating : .normal
    }

    @objc private func openPreferences() {
        // Select the settings tab in the main window instead of opening a separate preferences window
        guard let mainVC = mainViewController else { return }
        mainVC.model.selectSettings()
        showMainWindow()
    }

    /// Set while typing somewhere other than the search field.
    private var typingUndoManager: UndoManager? {
        guard mainViewController?.isEditingOtherText == true else { return nil }
        return NSApp.keyWindow?.firstResponder?.undoManager
    }

    @objc private func undoChange() {
        if let manager = typingUndoManager { return manager.undo() }
        mainViewController?.model.undo()
    }

    @objc private func redoChange() {
        if let manager = typingUndoManager { return manager.redo() }
        mainViewController?.model.redo()
    }

    /// Also sent by the button in Settings.
    @objc func openCleanup() {
        guard let model = mainViewController?.model else { return }
        let cleanup = cleanup ?? CleanupWindowController(model: model)
        self.cleanup = cleanup
        cleanup.show()
    }

    @objc private func newWorkspace() {
        mainViewController?.promptCreateWorkspace()
    }

    @objc private func newFolder() {
        mainViewController?.createFolderAndBeginRename(parentId: nil)
    }

    @objc private func navigateToPreviousWorkspace() {
        mainViewController?.navigateToPreviousWorkspace()
    }

    @objc private func navigateToNextWorkspace() {
        mainViewController?.navigateToNextWorkspace()
    }

    @objc private func quickSwitch() {
        showMainWindow()
        mainViewController?.toggleQuickSwitch()
    }

    @objc private func jumpToWorkspace(_ sender: NSMenuItem) {
        guard let controller = mainViewController, controller.model.workspaces.indices.contains(sender.tag - 1) else { return }
        showMainWindow()
        controller.jump(to: controller.model.workspaces[sender.tag - 1].id)
    }

    public func validateMenuItem(_ item: NSMenuItem) -> Bool {
        if item.action == #selector(undoChange) || item.action == #selector(redoChange) {
            let isUndo = item.action == #selector(undoChange)
            let title = isUndo ? tr("還原", "Undo") : tr("重做", "Redo")
            item.title = title
            if let manager = typingUndoManager { return isUndo ? manager.canUndo : manager.canRedo }
            let model = mainViewController?.model
            guard let name = isUndo ? model?.undoName : model?.redoName else { return false }
            item.title = tr("\(title)「\(name)」", "\(title) \(name)")
            return true
        }
        guard item.action == #selector(jumpToWorkspace(_:)) else { return true }
        let workspaces = mainViewController?.model.workspaces ?? []
        guard workspaces.indices.contains(item.tag - 1) else {
            item.title = tr("第 \(item.tag) 個工作區", "Workspace \(item.tag)")
            return false
        }
        item.title = workspaces[item.tag - 1].name
        return true
    }

    // MARK: - Swipe Gesture

    private func setupSwipeGesture() {
        SwipeGestureService.shared.delegate = mainViewController
        if let switcher = mainViewController?.workspaceSwitcherView {
            SwipeGestureService.shared.addExcludedView(switcher)
        }

        let enabled = UserDefaults.standard.bool(forKey: UserDefaultsKeys.swipeToSwitchEnabled)
        if enabled {
            SwipeGestureService.shared.enable(window: window!)
        }
    }

    // MARK: - Global Hotkey

    private func setupGlobalHotkey() {
        GlobalHotkeyService.shared.delegate = self
        GlobalHotkeyService.shared.registerAll()
    }

    func hotkeyServiceDidTrigger(_ shortcut: GlobalShortcut) {
        switch shortcut {
        case .toggleWindow: toggleWindow()
        case .search: toggleSearchPanel()
        case .capture: toggleCapturePanel()
        }
    }

    private func toggleCapturePanel() {
        if capturePanel == nil, let model = mainViewController?.model {
            capturePanel = CapturePanelController(model: model) { [weak self] in
                self?.mainViewController?.fetchTitleForNewLink(id: $0, url: $1)
            }
        }
        capturePanel?.toggle()
    }

    @objc private func toggleSearchPanel() {
        if searchPanel == nil, let model = mainViewController?.model {
            searchPanel = SearchPanelController(model: model, openLink: BrowserManager.open) { [weak self] in
                self?.mainViewController?.openNote($0)
            }
        }
        searchPanel?.toggle()
    }

    private func toggleWindow() {
        // Silently ignore when Always on Top is enabled
        let alwaysOnTopEnabled = UserDefaults.standard.bool(forKey: UserDefaultsKeys.alwaysOnTopEnabled)
        guard !alwaysOnTopEnabled else { return }

        guard let window = window else { return }

        if window.isVisible && !isUserHidden {
            // Hide window
            isUserHidden = true
            window.orderOut(nil)
        } else {
            // Show window
            isUserHidden = false
            if isAttachmentMode {
                WindowAttachmentService.shared.forceUpdate()
            }
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            if mainViewController?.model.state.isSettingsSelected == false {
                mainViewController?.focusSearch()
            }
        }
    }

    // MARK: - Window Attachment

    private func setupAttachmentService() {
        WindowAttachmentService.shared.delegate = self

        // Check for mutual exclusion with always on top
        let alwaysOnTopEnabled = UserDefaults.standard.bool(forKey: UserDefaultsKeys.alwaysOnTopEnabled)
        if alwaysOnTopEnabled {
            // Don't enable attachment if always on top is enabled
            return
        }

        let attachmentEnabled = UserDefaults.standard.bool(forKey: UserDefaultsKeys.sidebarAttachmentEnabled)
        guard attachmentEnabled else { return }

        // Load preferences
        let positionString = UserDefaults.standard.string(forKey: UserDefaultsKeys.sidebarPosition) ?? "right"
        let position: SidebarPosition = positionString == "left" ? .left : .right

        guard let browserBundleId = BrowserManager.resolveDefaultBrowserBundleId() else {
            print("AppDelegate: No browser bundle ID available for attachment")
            return
        }

        // Save current frame before entering attachment mode
        if let window = window {
            lastManualFrame = window.frame
        }

        isAttachmentMode = true
        updateWindowConstraints()

        WindowAttachmentService.shared.enable(browserBundleId: browserBundleId, position: position)
    }

    private func updateWindowConstraints() {
        guard let window = window else { return }

        if isAttachmentMode {
            // In attachment mode: allow unlimited height, disable manual movement
            window.minSize = NSSize(width: 280, height: 100)
            window.maxSize = NSSize(width: 520, height: 10000)
            window.isMovable = false
            window.isMovableByWindowBackground = false
        } else {
            // Manual mode: restore original constraints, enable movement
            window.minSize = NSSize(width: 280, height: 420)
            window.maxSize = Self.unlimitedSize
            window.isMovable = true
            window.isMovableByWindowBackground = true

            // Restore last manual frame if available
            if let lastFrame = lastManualFrame {
                window.setFrame(lastFrame, display: true, animate: false)
            }
        }
    }

    private func observeBrowserChanges() {
        NotificationCenter.default.addObserver(self, selector: #selector(handleLanguageChanged), name: .languageChanged, object: nil)
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleBrowserChanged),
            name: .defaultBrowserChanged,
            object: nil
        )

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleAlwaysOnTopSettingChanged),
            name: .alwaysOnTopSettingChanged,
            object: nil
        )

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleAttachmentSettingChanged),
            name: .attachmentSettingChanged,
            object: nil
        )

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleSidebarPositionChanged),
            name: .sidebarPositionChanged,
            object: nil
        )

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleToggleSidebarShortcutChanged),
            name: .toggleSidebarShortcutChanged,
            object: nil
        )

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleSwipeToSwitchSettingChanged),
            name: .swipeToSwitchSettingChanged,
            object: nil
        )
    }

    @objc private func handleBrowserChanged(_ notification: Notification) {
        guard isAttachmentMode,
              let bundleId = notification.userInfo?["bundleId"] as? String else {
            return
        }

        let positionString = UserDefaults.standard.string(forKey: UserDefaultsKeys.sidebarPosition) ?? "right"
        let position: SidebarPosition = positionString == "left" ? .left : .right

        WindowAttachmentService.shared.disable()
        WindowAttachmentService.shared.enable(browserBundleId: bundleId, position: position)
    }

    @objc private func handleAlwaysOnTopSettingChanged(_ notification: Notification) {
        guard let enabled = notification.userInfo?["enabled"] as? Bool else { return }

        alwaysOnTopMenuItem?.state = enabled ? .on : .off
        window?.level = enabled ? .floating : .normal

        // Reset user-hidden state when Always on Top changes
        if enabled {
            isUserHidden = false
        }

        // If enabling and attachment is active, disable attachment
        if enabled && isAttachmentMode {
            if let window = window {
                lastManualFrame = window.frame
            }
            WindowAttachmentService.shared.disable()
            isAttachmentMode = false
            updateWindowConstraints()
        }
    }

    @objc private func handleAttachmentSettingChanged(_ notification: Notification) {
        guard let enabled = notification.userInfo?["enabled"] as? Bool else { return }

        if enabled {
            // Enable attachment
            guard let browserBundleId = BrowserManager.resolveDefaultBrowserBundleId() else {
                print("AppDelegate: No browser bundle ID available for attachment")
                return
            }

            let positionString = notification.userInfo?["position"] as? String ?? "right"
            let position: SidebarPosition = positionString == "left" ? .left : .right

            if let window = window {
                lastManualFrame = window.frame
            }

            isAttachmentMode = true
            updateWindowConstraints()
            WindowAttachmentService.shared.enable(browserBundleId: browserBundleId, position: position)
        } else {
            // Disable attachment
            WindowAttachmentService.shared.disable()
            isAttachmentMode = false
            isUserHidden = false
            updateWindowConstraints()

            // Show window in case it was hidden
            window?.orderFront(nil)
        }
    }

    @objc private func handleSidebarPositionChanged(_ notification: Notification) {
        guard isAttachmentMode,
              let positionString = notification.userInfo?["position"] as? String,
              let browserBundleId = BrowserManager.resolveDefaultBrowserBundleId() else {
            return
        }

        let position: SidebarPosition = positionString == "left" ? .left : .right

        // Re-enable with new position
        WindowAttachmentService.shared.disable()
        WindowAttachmentService.shared.enable(browserBundleId: browserBundleId, position: position)
    }

    @objc private func handleToggleSidebarShortcutChanged() {
        GlobalHotkeyService.shared.registerAll()
    }

    @objc private func handleSwipeToSwitchSettingChanged() {
        let enabled = UserDefaults.standard.bool(forKey: UserDefaultsKeys.swipeToSwitchEnabled)
        if enabled {
            if let window {
                SwipeGestureService.shared.enable(window: window)
            }
        } else {
            SwipeGestureService.shared.disable()
        }
    }

    // MARK: - WindowAttachmentServiceDelegate

    func attachmentService(_ service: WindowAttachmentService, shouldPositionWindow frame: NSRect, animated: Bool) {
        guard let window = window else { return }

        // Always show window if hidden, even if frame hasn't changed
        if !window.isVisible {
            // Don't auto-show if user explicitly hid via shortcut
            guard !isUserHidden else { return }
            window.setFrame(frame, display: true, animate: false)
            window.orderFront(nil)
            return
        }

        // Bring window to front so it matches the browser window's z-order
        // (e.g., when switching between multiple browser windows)
        window.orderFront(nil)

        // Skip if frame hasn't changed and window is already visible
        if window.frame == frame { return }

        // Apply frame with smooth animation
        if animated {
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = 0.12
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                window.animator().setFrame(frame, display: true)
            })
        } else {
            window.setFrame(frame, display: true, animate: false)
        }
    }

    func attachmentServiceShouldHideWindow(_ service: WindowAttachmentService) {
        guard let window, window.isVisible else { return }
        window.orderOut(nil)
    }

    func attachmentServiceShouldShowWindow(_ service: WindowAttachmentService) {
        guard !isUserHidden else { return }
        window?.orderFront(nil)
    }
}
