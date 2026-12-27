import AppKit

@MainActor
final class MainViewController: NSViewController {
    let model: AppModel
    var noteServer: NoteServer?
    var sync: SyncService? {
        didSet { settingsViewController.sync = sync }
    }
    var updater: AppUpdater? {
        didSet { settingsViewController.updater = updater }
    }

    // Coordinators and child view controllers
    private let searchCoordinator = SearchCoordinator()
    private let nodeListViewController = NodeListViewController()
    private let settingsViewController = SettingsContentViewController()

    // UI Components
    private let workspaceSwitcher = WorkspaceSwitcherView(style: .defaultStyle)
    private let searchField = SearchBarView(style: .defaultSearch)
    private let tagBar = TagBarView()
    private let sidebar = SidebarView()
    private let topBar = NSView()
    /// The rounded surface that holds the bookmarks or the settings.
    private let card = NSView()
    private let header = WorkspaceHeaderView()
    private let bottomBar = NSView()
    private var quickSwitch: QuickSwitchView?
    private var wideConstraints: [NSLayoutConstraint] = []
    private var narrowConstraints: [NSLayoutConstraint] = []
    private var isWide = false
    private let pinnedTabsView = PinnedTabsView()
    private let scheduledLinksAccordion = ScheduledLinksAccordionView()
    private let pasteButton = IconTitleButton(
        title: tr("從剪貼簿加入連結", "Add Copied Link"),
        symbolName: "plus",
        style: .pasteAction
    )


    // Swipe animation views
    private var swipeClipContainer: NSView!         // Clips to bounds, contains content + preview
    private var workspaceContentStack: NSStackView! // The animated workspace content
    private var swipePreviewView: NSView?           // Container for preview snapshot + gradient
    private var swipePreviewSnapshot: NSImage?      // Cached snapshot of adjacent workspace
    private var swipePreviewDirection: SwipeDirection? // Direction the snapshot was captured for

    // State
    private var isReloadScheduled = false
    private var hasLoaded = false
    private var lastWorkspaceId: UUID?
    private(set) var dialog: CardDialog?
    private var returnsToSearch = false
    /// Tags in the sidebar whose lower levels are listed, lowercased. All start closed.
    private var expandedTags: Set<String> = []
    private var pendingWorkspaceRenameId: UUID?
    private var isSwipeAnimating = false
    private var suppressNodeAnimations = false          // Suppresses collection view animations during swipe transitions
    private var swipeColorAnimationFromColor: NSColor?  // Set before workspace switch to trigger animated color transition

    init(model: AppModel) {
        self.model = model
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    override func loadView() {
        let view = NSView()
        view.wantsLayer = true
        self.view = view
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        setupChildViewControllers()
        setupUI()
        setupSearchCoordinator()
        setupNodeListCallbacks()
        bindModel()
        reloadData()

        // Listen for favicon updates
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleFaviconUpdate),
            name: .init("UpdateLinkFavicon"),
            object: nil
        )
    }

    // MARK: - Setup

    private func setupChildViewControllers() {
        addChild(nodeListViewController)
        addChild(settingsViewController)
    }

    private func setupUI() {
        // Workspace switcher
        workspaceSwitcher.translatesAutoresizingMaskIntoConstraints = false
        workspaceSwitcher.onWorkspaceSelected = { [weak self] workspaceId in
            self?.model.selectWorkspace(id: workspaceId)
        }
        workspaceSwitcher.onWorkspaceRightClick = { [weak self] workspaceId, point in
            self?.showWorkspaceContextMenu(for: workspaceId, at: point)
        }
        workspaceSwitcher.onAddWorkspace = { [weak self] in
            self?.promptCreateWorkspace()
        }
        workspaceSwitcher.onWorkspaceRename = { [weak self] workspaceId, newName in
            self?.model.renameWorkspace(id: workspaceId, newName: newName)
        }
        workspaceSwitcher.onSettingsSelected = { [weak self] in
            self?.model.selectSettings()
        }

        // Search field
        searchField.translatesAutoresizingMaskIntoConstraints = false
        searchField.onTextChange = { [weak self] text in
            self?.nodeListViewController.clearSelections()
            self?.searchCoordinator.updateQuery(text)
        }

        tagBar.translatesAutoresizingMaskIntoConstraints = false
        tagBar.onToggle = { [weak self] tag in
            self?.nodeListViewController.clearSelections()
            self?.searchCoordinator.toggleTag(tag)
        }

        searchField.onMove = { [weak self] in self?.nodeListViewController.moveHighlight(by: $0) }
        searchField.onSubmit = { [weak self] in self?.nodeListViewController.openHighlighted() }
        searchField.onCancel = { [weak self] in
            guard let self else { return }
            self.searchField.text = ""
            _ = self.searchCoordinator.clearAll()
        }
        sidebar.translatesAutoresizingMaskIntoConstraints = false
        sidebar.isHidden = true
        sidebar.onTagToggled = { [weak self] tag in
            // Picking a tag also shows what can narrow it.
            self?.expandedTags.insert(tag.lowercased())
            self?.tagBar.onToggle?(tag)
        }
        sidebar.onTagExpanded = { [weak self] tag in
            guard let self else { return }
            let key = tag.lowercased()
            if self.expandedTags.remove(key) == nil { self.expandedTags.insert(key) }
            self.updateTags(self.visibleTags)
        }
        sidebar.onWorkspaceSelected = workspaceSwitcher.onWorkspaceSelected
        sidebar.onWorkspaceMenu = workspaceSwitcher.onWorkspaceRightClick
        sidebar.onWorkspaceRename = workspaceSwitcher.onWorkspaceRename
        sidebar.onAddWorkspace = workspaceSwitcher.onAddWorkspace
        sidebar.onSettingsSelected = workspaceSwitcher.onSettingsSelected
        sidebar.canDropNode = { [weak self] nodeId, workspaceId in
            guard let self else { return false }
            return self.nodeListViewController.draggedNodeIds(from: nodeId).contains {
                self.model.workspaceId(forNodeId: $0).map { $0 != workspaceId } ?? false
            }
        }
        sidebar.onNodeDropped = { [weak self] nodeId, workspaceId in
            guard let self else { return }
            self.model.moveNodesToWorkspace(nodeIds: self.nodeListViewController.draggedNodeIds(from: nodeId), toWorkspaceId: workspaceId)
            self.nodeListViewController.clearSelections()
        }
        sidebar.onDrop = { [weak self] item, drop in
            switch item {
            case .workspace(let id): self?.model.placeWorkspace(id: id, group: drop.group, before: drop.before)
            case .group(let name): self?.model.placeGroup(name, before: drop.before)
            }
        }
        sidebar.onGroupToggled = { [weak self] in self?.model.toggleGroup($0) }
        sidebar.tagMenu = { [weak self] in self?.menu(forTag: $0) ?? NSMenu() }
        sidebar.groupMenu = { [weak self] in self?.menu(forGroup: $0) ?? NSMenu() }

        // Pinned tabs
        pinnedTabsView.onLinkClicked = { [weak self] linkId in
            guard let self, let link = self.model.pinnedLinkById(linkId) else { return }
            self.openLink(link)
        }
        pinnedTabsView.onLinkRightClicked = { [weak self] linkId, event in
            self?.showPinnedTabContextMenu(for: linkId, at: event)
        }

        // Paste button
        pasteButton.translatesAutoresizingMaskIntoConstraints = false
        pasteButton.target = self
        pasteButton.action = #selector(pasteLink)

        // Node list view
        nodeListViewController.view.translatesAutoresizingMaskIntoConstraints = false

        // Settings view
        settingsViewController.appModel = model
        settingsViewController.view.translatesAutoresizingMaskIntoConstraints = false
        settingsViewController.view.isHidden = true

        // Layout
        topBar.translatesAutoresizingMaskIntoConstraints = false
        topBar.addSubview(workspaceSwitcher)

        bottomBar.translatesAutoresizingMaskIntoConstraints = false
        bottomBar.addSubview(pasteButton)

        // Scheduled links accordion (docked above paste button)
        scheduledLinksAccordion.onRowSelected = { [weak self] linkId in
            guard let self, let link = self.linkById(linkId) else { return }
            self.openLink(link)
        }
        scheduledLinksAccordion.onRowContextMenu = { [weak self] linkId, event in
            self?.showScheduledRowMenu(linkId: linkId, event: event)
        }

        // Workspace content stack (animated during swipe)
        let contentStack = NSStackView(views: [pinnedTabsView, scheduledLinksAccordion, nodeListViewController.view, bottomBar])
        contentStack.orientation = .vertical
        contentStack.spacing = 10
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        contentStack.alignment = .centerX
        contentStack.wantsLayer = true
        workspaceContentStack = contentStack

        // Clipping container for swipe animation
        let clipContainer = NSView()
        clipContainer.translatesAutoresizingMaskIntoConstraints = false
        clipContainer.wantsLayer = true
        clipContainer.layer?.masksToBounds = true
        swipeClipContainer = clipContainer
        clipContainer.addSubview(contentStack)

        card.translatesAutoresizingMaskIntoConstraints = false
        card.addFloatingShadow(opacity: 0.08, radius: 8, y: -1)
        card.layer?.backgroundColor = Palette.surface.cgColor
        card.layer?.cornerRadius = LayoutConstants.cardCornerRadius
        card.layer?.borderWidth = 1
        card.layer?.borderColor = Palette.hairline.cgColor
        header.addButton.onClick = { [weak self] in self?.pasteLink() }
        header.onChooseBrowser = { [weak self] in self?.chooseBrowser(from: $0) }

        // Outer stack: header, searchField, then the swipe clip container
        let stack = NSStackView(views: [header, searchField, tagBar, clipContainer])
        stack.orientation = .vertical
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.alignment = .centerX

        view.addSubview(card)
        view.addSubview(topBar)
        view.addSubview(sidebar)
        card.addSubview(stack)
        card.addSubview(settingsViewController.view)

        let stackTop = stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 10)
        stackTop.priority = .defaultLow
        stack.topAnchor.constraint(greaterThanOrEqualTo: card.topAnchor, constant: 10).isActive = true
        // Fills the window up to a readable width.
        let settingsWidth = settingsViewController.view.widthAnchor.constraint(equalTo: stack.widthAnchor)
        // Below the window's own size, so this never narrows the window.
        settingsWidth.priority = NSLayoutConstraint.Priority(NSLayoutConstraint.Priority.windowSizeStayPut.rawValue - 10)

        NSLayoutConstraint.activate([
            workspaceSwitcher.leadingAnchor.constraint(equalTo: topBar.leadingAnchor),
            workspaceSwitcher.trailingAnchor.constraint(equalTo: topBar.trailingAnchor),
            workspaceSwitcher.topAnchor.constraint(equalTo: topBar.topAnchor),
            workspaceSwitcher.bottomAnchor.constraint(equalTo: topBar.bottomAnchor),

            pasteButton.leadingAnchor.constraint(equalTo: bottomBar.leadingAnchor),
            pasteButton.trailingAnchor.constraint(equalTo: bottomBar.trailingAnchor),
            pasteButton.topAnchor.constraint(equalTo: bottomBar.topAnchor),
            pasteButton.bottomAnchor.constraint(equalTo: bottomBar.bottomAnchor),

            bottomBar.leadingAnchor.constraint(equalTo: contentStack.leadingAnchor),
            bottomBar.trailingAnchor.constraint(equalTo: contentStack.trailingAnchor),

            // Content stack fills the clip container
            contentStack.leadingAnchor.constraint(equalTo: clipContainer.leadingAnchor),
            contentStack.trailingAnchor.constraint(equalTo: clipContainer.trailingAnchor),
            contentStack.topAnchor.constraint(equalTo: clipContainer.topAnchor),
            contentStack.bottomAnchor.constraint(equalTo: clipContainer.bottomAnchor),

            // Clip container fills width of outer stack
            clipContainer.leadingAnchor.constraint(equalTo: stack.leadingAnchor),
            sidebar.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: LayoutConstants.windowPadding),
            sidebar.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: LayoutConstants.windowPadding),
            sidebar.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -LayoutConstants.windowPadding),
            topBar.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: LayoutConstants.windowPadding),
            topBar.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -LayoutConstants.windowPadding),
            topBar.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 4),
            card.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -LayoutConstants.windowPadding),
            card.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -LayoutConstants.windowPadding),
            clipContainer.trailingAnchor.constraint(equalTo: stack.trailingAnchor),

            // The card reaches up beside the window buttons; its content starts below the title bar.
            stack.topAnchor.constraint(greaterThanOrEqualTo: view.safeAreaLayoutGuide.topAnchor, constant: 4),
            stackTop,
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -8),

            topBar.heightAnchor.constraint(equalToConstant: 30),
            bottomBar.heightAnchor.constraint(equalToConstant: pasteButton.style.height)
        ])

        NSLayoutConstraint.activate([
            header.leadingAnchor.constraint(equalTo: stack.leadingAnchor, constant: 2),
            header.trailingAnchor.constraint(equalTo: stack.trailingAnchor, constant: -2),
            searchField.leadingAnchor.constraint(equalTo: stack.leadingAnchor, constant: 2),
            searchField.trailingAnchor.constraint(equalTo: stack.trailingAnchor, constant: -2),
            tagBar.leadingAnchor.constraint(equalTo: stack.leadingAnchor, constant: 2),
            tagBar.trailingAnchor.constraint(equalTo: stack.trailingAnchor, constant: -2),
            pinnedTabsView.leadingAnchor.constraint(equalTo: contentStack.leadingAnchor, constant: 2),
            pinnedTabsView.trailingAnchor.constraint(equalTo: contentStack.trailingAnchor, constant: -2),
            scheduledLinksAccordion.leadingAnchor.constraint(equalTo: contentStack.leadingAnchor, constant: 2),
            scheduledLinksAccordion.trailingAnchor.constraint(equalTo: contentStack.trailingAnchor, constant: -2),
        ])

        wideConstraints = [
            card.leadingAnchor.constraint(equalTo: sidebar.trailingAnchor, constant: LayoutConstants.windowPadding),
            card.topAnchor.constraint(equalTo: view.topAnchor, constant: LayoutConstants.windowPadding),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -16)
        ]
        narrowConstraints = [
            card.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: LayoutConstants.windowPadding),
            card.topAnchor.constraint(equalTo: topBar.bottomAnchor, constant: 6),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 8),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -8)
        ]
        applyLayout()

        // Settings view constraints
        NSLayoutConstraint.activate([
            settingsViewController.view.centerXAnchor.constraint(equalTo: stack.centerXAnchor),
            settingsViewController.view.widthAnchor.constraint(lessThanOrEqualToConstant: LayoutConstants.settingsMaxWidth),
            settingsWidth,
            settingsViewController.view.topAnchor.constraint(equalTo: stack.topAnchor),
            settingsViewController.view.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -1)
        ])
    }

    private func setupSearchCoordinator() {
        searchCoordinator.onQueryChanged = { [weak self] _ in
            self?.reloadData()
        }
    }

    private func setupNodeListCallbacks() {
        nodeListViewController.nodeProvider = { [weak self] in
            guard let self else { return [] }
            let visible = ScheduledLinkFiltering.hideScheduled(self.model.currentWorkspace.items)
            return self.searchCoordinator.filter(nodes: visible)
        }

        nodeListViewController.workspacesProvider = { [weak self] in
            self?.model.workspaces ?? []
        }

        nodeListViewController.currentWorkspaceIdProvider = { [weak self] in
            self?.model.currentWorkspace.id
        }

        nodeListViewController.findNodeById = { [weak self] id in
            self?.model.nodeById(id)
        }

        nodeListViewController.findNodeLocation = { [weak self] id in
            self?.model.location(of: id)
        }

        nodeListViewController.onAllFoldersExpanded = { [weak self] in self?.model.setAllFoldersExpanded($0) }
        header.foldersButton.onClick = { [weak self] in
            guard let model = self?.model else { return }
            model.setAllFoldersExpanded(!model.hasExpandedFolder)
        }
        nodeListViewController.onLayoutChosen = { [weak self] in
            guard let model = self?.model else { return }
            model.setLayout(id: model.currentWorkspace.id, $0)
        }
        header.layoutButton.onClick = { [weak self] in
            guard let self else { return }
            let menu = NSMenu()
            BookmarkLayout.addItems(to: menu, current: self.model.currentWorkspace.layout ?? .list) { [weak self] in
                self?.nodeListViewController.onLayoutChosen?($0)
            }
            RowDetail.addItems(to: menu) { [weak self] in self?.nodeListViewController.redrawRows() }
            let button = self.header.layoutButton
            menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.maxY + 4), in: button)
        }
        nodeListViewController.onManageShared = { [weak self] in self?.model.selectWorkspace(id: Workspace.sharedId) }
        nodeListViewController.onNodeSelected = { [weak self] nodeId in
            guard let self, let node = self.model.nodeAcrossWorkspaces(id: nodeId) else { return }
            switch node {
            case .link(let link):
                self.openLink(link)
            case .note(let note):
                self.openNote(note)
            case .folder:
                break
            }
        }

        nodeListViewController.onFolderToggled = { [weak self] folderId, _ in
            guard let self else { return }
            if self.searchCoordinator.isSearchActive { return }
            if folderId == Workspace.sharedId {
                self.model.setFolderExpanded(id: folderId, isExpanded: self.model.state.isSharedCollapsed)
            } else if let node = self.model.nodeById(folderId), case .folder(let folder) = node {
                self.model.setFolderExpanded(id: folder.id, isExpanded: !folder.isExpanded)
            }
        }

        nodeListViewController.onNodeMoved = { [weak self] nodeId, targetParentId, targetIndex, isShared in
            guard let model = self?.model else { return }
            let destination = isShared ? Workspace.sharedId : model.currentWorkspace.id
            model.moveNodeToWorkspace(id: nodeId, workspaceId: destination, parentId: targetParentId, index: targetIndex)
        }

        nodeListViewController.onNodeDeleted = { [weak self] nodeId in
            self?.model.deleteNode(id: nodeId)
        }

        nodeListViewController.onNodeRenamed = { [weak self] nodeId, newName in
            self?.model.renameNode(id: nodeId, newName: newName)
        }

        nodeListViewController.onNodeMovedToWorkspace = { [weak self] nodeId, workspaceId in
            self?.model.moveNodeToWorkspace(id: nodeId, workspaceId: workspaceId)
        }

        nodeListViewController.onBulkNodesMovedToWorkspace = { [weak self] nodeIds, workspaceId in
            self?.model.moveNodesToWorkspace(nodeIds: nodeIds, toWorkspaceId: workspaceId)
        }

        nodeListViewController.onBulkNodesGrouped = { [weak self] nodeIds, folderName in
            self?.model.groupNodesInNewFolder(nodeIds: nodeIds, folderName: folderName)
        }

        nodeListViewController.onBulkNodesCopied = { [weak self] nodeIds in
            self?.handleBulkCopyLinks(nodeIds)
        }

        nodeListViewController.onBulkNodesDeleted = { [weak self] nodeIds in
            guard let self else { return }
            self.model.deleteNodes(ids: nodeIds)
        }

        nodeListViewController.onNewFolderRequested = { [weak self] parentId in
            self?.createFolderAndBeginRename(parentId: parentId)
        }

        nodeListViewController.onNewNoteRequested = { [weak self] parentId in
            self?.createNoteAndBeginRename(parentId: parentId)
        }

        nodeListViewController.onLinkUrlEdited = { [weak self] nodeId, newUrl in
            self?.model.updateLinkUrl(id: nodeId, newUrl: newUrl)
        }

        nodeListViewController.onOpenFolderLinks = { [weak self] folderId in
            guard let self, let node = self.model.nodeById(folderId),
                  case .folder(let folder) = node else { return }
            for child in folder.children {
                if case .link(let link) = child {
                    self.openLink(link)
                }
            }
        }

        nodeListViewController.onBulkOpenLinks = { [weak self] nodeIds in
            guard let self else { return }
            for nodeId in nodeIds {
                guard let node = self.model.nodeById(nodeId) else { continue }
                switch node {
                case .link(let link):
                    self.openLink(link)
                case .note:
                    break
                case .folder(let folder):
                    for child in folder.children {
                        if case .link(let link) = child {
                            self.openLink(link)
                        }
                    }
                }
            }
        }

        nodeListViewController.onPinLink = { [weak self] nodeId in
            self?.model.pinLink(id: nodeId)
        }

        nodeListViewController.canPinLink = { [weak self] in
            self?.model.canPinMore ?? false
        }

        nodeListViewController.onLinkScheduled = { [weak self] id, date in
            self?.model.scheduleLink(id: id, at: date)
        }

        nodeListViewController.onEditTags = { [weak self] id in
            guard let self, let link = self.linkById(id) else { return }
            self.present(TagDialog(title: tr("「\(link.title)」的標籤", "Tags for “\(link.title)”"), message: nil, tags: link.tags, known: self.model.allTags) { [weak self] in
                self?.model.setLinkTags(id: id, tags: $0)
            })
        }

        nodeListViewController.onAddTags = { [weak self] ids in
            guard let self else { return }
            self.present(TagDialog(title: tr("加上標籤", "Add Tags"), message: tr("會加到所有選取的連結，包括資料夾裡的連結。原有的標籤會保留。", "They are added to every selected link, including those in folders. Existing tags stay."),
                                   tags: [], known: self.model.allTags) { [weak self] in
                self?.model.addTags($0, toNodeIds: ids)
            })
        }

        nodeListViewController.onEditUrlRequested = { [weak self] link in
            self?.present(TextDialog(title: tr("編輯網址", "Edit Address"), value: link.url, placeholder: "https://example.com") { [weak self] url in
                guard url != link.url else { return }
                self?.nodeListViewController.onLinkUrlEdited?(link.id, url)
            })
        }

        nodeListViewController.onOpenLinkIn = { [weak self] id, target in
            guard case .link(let link)? = self?.model.nodeAcrossWorkspaces(id: id), let url = URL(string: link.url) else { return }
            BrowserManager.open(url: url, in: target)
        }

        nodeListViewController.onShowWorkspace = { [weak self] id in self?.model.selectWorkspace(id: id) }

        nodeListViewController.onLinkScheduleCleared = { [weak self] id in
            self?.model.cancelSchedule(id: id)
        }

        nodeListViewController.onChangeIconRequested = { [weak self] nodeId, anchorView in
            guard let self, let node = self.model.nodeById(nodeId) else { return }
            switch node {
            case .link(let link):
                self.showIconPicker(for: nodeId, relativeTo: anchorView, hasCustomIcon: link.customIcon != nil, kind: .link)
            case .note(let note):
                self.showIconPicker(for: nodeId, relativeTo: anchorView, hasCustomIcon: note.customIcon != nil, kind: .note)
            case .folder:
                break
            }
        }
    }

    private func bindModel() {
        model.onChange = { [weak self] in
            guard let self else { return }
            if self.isReloadScheduled { return }
            self.isReloadScheduled = true
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.isReloadScheduled = false
                self.reloadData()
            }
        }
    }

    // MARK: - Data Reload

    private func reloadData() {
        // Cancel any in-progress inline rename if node is deleted
        if let renameId = nodeListViewController.inlineRenameNodeId,
           model.nodeById(renameId) == nil {
            nodeListViewController.cancelInlineRename()
        }

        reloadWorkspaceMenu()

        // Notify settings view that workspaces may have changed
        settingsViewController.notifyWorkspacesChanged()

        // Clear selections when workspace changes
        let currentWorkspaceId = model.currentWorkspace.id
        if hasLoaded && currentWorkspaceId != lastWorkspaceId {
            nodeListViewController.clearSelections()
            lastWorkspaceId = currentWorkspaceId
        }

        Palette.accent = model.currentWorkspace.colorId.color

        // Check if settings is selected
        if model.state.isSettingsSelected {
            nodeListViewController.clearSelections()
            showSettingsContent()
        } else {
            showWorkspaceContent()
            applyWorkspaceStyling()
            let tags = visibleTags
            searchCoordinator.keepOnlyTags(tags.map(\.tag))
            updateTags(tags)
            updateSearchPlaceholder()
            header.update(model.currentWorkspace)
            header.updateFolders(hasFolders: model.hasFolders && !searchCoordinator.isSearchActive, hasExpanded: model.hasExpandedFolder)
            pinnedTabsView.update(pinnedLinks: model.currentWorkspace.pinnedLinks)
            if searchCoordinator.isSearchActive {
                scheduledLinksAccordion.isHidden = true
            } else {
                scheduledLinksAccordion.update(entries: model.scheduledLinks(in: model.currentWorkspace.id))
            }
            let workspaceItems = model.currentWorkspace.items
            let visibleItems = searchCoordinator.isSearchActive
                ? workspaceItems
                : ScheduledLinkFiltering.hideScheduled(workspaceItems)
            let filteredNodes = searchCoordinator.filter(nodes: visibleItems)
            let forceExpand = searchCoordinator.isSearchActive
            nodeListViewController.isSearchActive = searchCoordinator.isSearchActive
            nodeListViewController.bookmarkLayout = model.currentWorkspace.layout ?? .list
            let animated = !suppressNodeAnimations
            nodeListViewController.reloadData(with: filteredNodes, shared: sharedSection, elsewhere: matchesElsewhere, forceExpand: forceExpand, animated: animated)
        }
        hasLoaded = true
    }

    /// Tags of everything listed in the current workspace.
    private var visibleTags: [TagCount] {
        Tags.counts(in: model.currentWorkspace.items + (model.isSharedSelected ? [] : model.state.shared.items))
    }

    private var sharedSection: SharedSection? {
        // Their own page lists them directly.
        if model.isSharedSelected { return nil }
        let items = model.state.shared.items
        let nodes = searchCoordinator.isSearchActive ? searchCoordinator.filter(nodes: items) : ScheduledLinkFiltering.hideScheduled(items)
        guard !nodes.isEmpty else { return nil }
        return SharedSection(nodes: nodes, isExpanded: !model.state.isSharedCollapsed)
    }

    private var matchesElsewhere: [WorkspaceMatches] {
        searchCoordinator.matchesElsewhere(in: model.workspaces, current: model.currentWorkspace.id)
    }

    private func updateTags(_ tags: [TagCount]) {
        let picked = searchCoordinator.selectedTags
        tagBar.update(Tags.barItems(tags, picked: picked))
        updateSidebar(tags: Tags.barItems(tags, picked: picked, expanded: expandedTags))
        tagBar.isHidden = isWide || tags.isEmpty
    }

    private func updateSidebar(tags: [TagBarItem]) {
        let selectedId = model.state.isSettingsSelected ? nil : model.currentWorkspace.id
        sidebar.update(SidebarContent(
            blocks: SidebarContent.blocks(for: model.workspaces, collapsed: model.state.collapsedGroups, selectedId: selectedId),
            sharedCount: BookmarkExporter.linkCount(in: [model.state.shared]),
            tags: tags, selectedId: selectedId
        ))
    }

    /// Wide windows use the sidebar; narrow ones use the row of workspaces and tags at the top.
    private func applyLayout() {
        sidebar.isHidden = !isWide
        topBar.isHidden = isWide
        header.isHidden = !isWide || model.state.isSettingsSelected
        bottomBar.isHidden = isWide
        let (on, off) = isWide ? (wideConstraints, narrowConstraints) : (narrowConstraints, wideConstraints)
        NSLayoutConstraint.deactivate(off)
        NSLayoutConstraint.activate(on)
        updateSearchPlaceholder()
    }

    override func viewWillLayout() {
        super.viewWillLayout()
        let wide = view.bounds.width >= LayoutConstants.wideLayoutWidth
        guard wide != isWide else { return }
        isWide = wide
        applyLayout()
        tagBar.isHidden = wide || model.state.isSettingsSelected || visibleTags.isEmpty
    }

    // MARK: - Quick switch

    private func present(_ new: CardDialog) {
        closeQuickSwitch()
        closeDialog()
        // While searching, the cursor goes back to the search afterwards.
        returnsToSearch = (view.window?.firstResponder as? NSView)?.isDescendant(of: searchField) ?? false
        new.onClose = { [weak self] in self?.closeDialog() }
        new.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(new)
        NSLayoutConstraint.activate([
            new.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            new.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            new.topAnchor.constraint(equalTo: view.topAnchor),
            new.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        dialog = new
        new.focus()
    }

    private func closeDialog() {
        guard let old = dialog else { return }
        dialog = nil
        view.window?.makeFirstResponder(nil)
        old.removeFromSuperview()
        if returnsToSearch, !model.state.isSettingsSelected { focusSearchField() }
    }

    func toggleQuickSwitch() {
        closeDialog()
        guard quickSwitch == nil else {
            closeQuickSwitch()
            return
        }
        let overlay = QuickSwitchView(
            workspaces: model.selectableWorkspaces,
            currentId: model.state.isSettingsSelected ? nil : model.currentWorkspace.id,
            onChoose: { [weak self] in self?.jump(to: $0) },
            onClose: { [weak self] in self?.closeQuickSwitch() }
        )
        overlay.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(overlay)
        NSLayoutConstraint.activate([
            overlay.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            overlay.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            overlay.topAnchor.constraint(equalTo: view.topAnchor),
            overlay.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        quickSwitch = overlay
        overlay.focus()
    }

    /// Selects a workspace and leaves the cursor in the search field.
    func jump(to id: UUID) {
        closeDialog()
        closeQuickSwitch()
        model.selectWorkspace(id: id)
        workspaceSwitcher.scrollToWorkspace(id: id)
        focusSearchField()
    }

    private func focusSearchField() {
        // Settings hides the field until the next reload, and a hidden field cannot take the cursor.
        searchField.isHidden = false
        searchField.focus()
    }

    private func closeQuickSwitch() {
        guard let overlay = quickSwitch else { return }
        quickSwitch = nil
        overlay.removeFromSuperview()
        if !model.state.isSettingsSelected { focusSearchField() }
    }

    /// Goes to the search field, leaving Settings if it is open.
    func focusSearch() {
        closeDialog()
        closeQuickSwitch()
        if model.state.isSettingsSelected {
            let last = UserDefaults.standard.string(forKey: UserDefaultsKeys.lastSelectedWorkspaceId).flatMap(UUID.init)
            model.selectWorkspace(id: model.selectableWorkspaces.first { $0.id == last }?.id ?? model.currentWorkspace.id)
        }
        focusSearchField()
    }

    /// Narrow windows have no header, so the placeholder says where this workspace's links open.
    private func updateSearchPlaceholder() {
        let workspace = model.currentWorkspace
        var text = tr("搜尋所有書籤（⌘F）", "Search all bookmarks (⌘F)")
        if !isWide, workspace.browserBundleId != nil, let target = BrowserManager.target(for: workspace) {
            text = tr("搜尋 → \(BrowserManager.displayName(for: target))", "Search → \(BrowserManager.displayName(for: target))")
        }
        if searchField.placeholder != text { searchField.placeholder = text }
    }

    private func chooseBrowser(from view: NSView) {
        let workspace = model.currentWorkspace
        let menu = BrowserMenu.forWorkspace(workspace) { [weak self] target in
            self?.model.setWorkspaceBrowser(id: workspace.id, bundleId: target?.bundleId, profile: target?.profile)
        }
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: view.bounds.maxY + 4), in: view)
    }

    private func reloadWorkspaceMenu() {
        let workspaces = model.selectableWorkspaces

        workspaceSwitcher.workspaces = workspaces.map { workspace in
            WorkspaceSwitcherView.WorkspaceItem(
                id: workspace.id,
                name: workspace.name,
                colorId: workspace.colorId
            )
        }

        workspaceSwitcher.isSettingsSelected = model.state.isSettingsSelected

        if model.state.isSettingsSelected {
            workspaceSwitcher.selectedWorkspaceId = nil
            workspaceSwitcher.workspaceColor = .settingsBackground
        } else {
            let selectedId = model.currentWorkspace.id
            workspaceSwitcher.selectedWorkspaceId = selectedId
            workspaceSwitcher.workspaceColor = model.currentWorkspace.colorId
        }

        handlePendingWorkspaceRename()
    }

    private func applyWorkspaceStyling() {
        let newColor = model.currentWorkspace.colorId.windowColor
        nodeListViewController.workspaceColor = model.currentWorkspace.colorId

        if let fromColor = swipeColorAnimationFromColor {
            // Animate background color transition during swipe
            swipeColorAnimationFromColor = nil
            view.layer?.backgroundColor = fromColor.cgColor
            view.window?.backgroundColor = fromColor

            NSAnimationContext.runAnimationGroup({ context in
                context.duration = ThemeConstants.Animation.durationSlow
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                context.allowsImplicitAnimation = true
                self.view.layer?.backgroundColor = newColor.cgColor
                self.view.window?.backgroundColor = newColor
            })
        } else {
            view.layer?.backgroundColor = newColor.cgColor
            view.window?.backgroundColor = newColor
        }
    }

    private func showSettingsContent() {
        // Hide workspace content
        searchField.isHidden = true
        header.isHidden = true
        tagBar.isHidden = true
        updateSidebar(tags: [])
        pinnedTabsView.isHidden = true
        scheduledLinksAccordion.isHidden = true
        pasteButton.isHidden = true
        nodeListViewController.view.isHidden = true

        // Show settings content
        settingsViewController.view.isHidden = false

        // Apply settings background color
        let settingsColor = ThemeConstants.Colors.settingsBackground

        if let fromColor = swipeColorAnimationFromColor {
            swipeColorAnimationFromColor = nil
            view.layer?.backgroundColor = fromColor.cgColor
            view.window?.backgroundColor = fromColor

            NSAnimationContext.runAnimationGroup({ context in
                context.duration = ThemeConstants.Animation.durationSlow
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                context.allowsImplicitAnimation = true
                self.view.layer?.backgroundColor = settingsColor.cgColor
                self.view.window?.backgroundColor = settingsColor
            })
        } else {
            view.layer?.backgroundColor = settingsColor.cgColor
            view.window?.backgroundColor = settingsColor
        }
    }

    private func showWorkspaceContent() {
        // Show workspace content
        searchField.isHidden = false
        header.isHidden = !isWide
        pinnedTabsView.isHidden = model.currentWorkspace.pinnedLinks.isEmpty
        pasteButton.isHidden = false
        nodeListViewController.view.isHidden = false

        // Hide settings content
        settingsViewController.view.isHidden = true
    }

    // MARK: - Workspace Management

    private func showSharedMenu(at point: NSPoint) {
        model.selectWorkspace(id: Workspace.sharedId)
        let menu = NSMenu()
        let browserItem = NSMenuItem(title: tr("在這一頁的連結開啟方式", "Open Links on This Page With"), action: nil, keyEquivalent: "")
        browserItem.submenu = BrowserMenu.forWorkspace(model.state.shared) { [weak self] target in
            self?.model.setWorkspaceBrowser(id: Workspace.sharedId, bundleId: target?.bundleId, profile: target?.profile)
        }
        menu.addItem(browserItem)
        menu.popUp(positioning: nil, at: view.convert(point, from: nil), in: view)
    }

    private func showWorkspaceContextMenu(for workspaceId: UUID, at point: NSPoint) {
        if workspaceId == Workspace.sharedId { return showSharedMenu(at: point) }
        // Temporarily select the workspace for context menu actions
        let previousWorkspaceId = model.currentWorkspace.id
        if previousWorkspaceId != workspaceId {
            model.selectWorkspace(id: workspaceId)
        }

        let menu = NSMenu()
        let canDelete = model.workspaces.count > 1
        guard let workspace = model.workspaces.first(where: { $0.id == workspaceId }) else { return }
        let canMoveLeft = model.canMoveWorkspace(id: workspaceId, direction: .left)
        let canMoveRight = model.canMoveWorkspace(id: workspaceId, direction: .right)

        let renameItem = NSMenuItem(title: tr("重新命名工作區…", "Rename Workspace…"), action: #selector(renameWorkspaceFromMenu), keyEquivalent: "")
        renameItem.target = self
        menu.addItem(renameItem)

        let colorItem = NSMenuItem(title: tr("變更顏色", "Change Color"), action: nil, keyEquivalent: "")
        let colorSubmenu = NSMenu()
        for colorId in WorkspaceColorId.allCases {
            let colorMenuItem = NSMenuItem(title: colorId.name, action: #selector(changeColorTo(_:)), keyEquivalent: "")
            colorMenuItem.target = self
            colorMenuItem.representedObject = colorId
            colorMenuItem.image = createColorPreviewImage(color: colorId.color)
            if colorId == model.currentWorkspace.colorId {
                colorMenuItem.state = .on
            }
            colorSubmenu.addItem(colorMenuItem)
        }
        colorItem.submenu = colorSubmenu
        menu.addItem(colorItem)

        let browserItem = NSMenuItem(title: tr("連結開啟方式", "Open Links With"), action: nil, keyEquivalent: "")
        browserItem.submenu = BrowserMenu.forWorkspace(model.currentWorkspace) { [weak self] target in
            self?.model.setWorkspaceBrowser(id: workspaceId, bundleId: target?.bundleId, profile: target?.profile)
        }
        menu.addItem(browserItem)

        let groupItem = NSMenuItem(title: tr("群組", "Group"), action: nil, keyEquivalent: "")
        groupItem.submenu = groupSubmenu(for: workspace)
        menu.addItem(groupItem)

        menu.addItem(ActionMenuItem(title: tr("匯出成 HTML…", "Export as HTML…")) { [weak self] in
            guard let self, let message = ExportPanel.exportHTML([workspace]) else { return }
            let alert = NSAlert()
            alert.messageText = message
            if let window = self.view.window { alert.beginSheetModal(for: window) } else { alert.runModal() }
        })

        if canMoveLeft || canMoveRight {
            menu.addItem(NSMenuItem.separator())

            if canMoveLeft {
                let moveLeftItem = NSMenuItem(title: isWide ? tr("往上移", "Move Up") : tr("往左移", "Move Left"), action: #selector(moveWorkspaceLeft), keyEquivalent: "")
                moveLeftItem.target = self
                menu.addItem(moveLeftItem)
            }

            if canMoveRight {
                let moveRightItem = NSMenuItem(title: isWide ? tr("往下移", "Move Down") : tr("往右移", "Move Right"), action: #selector(moveWorkspaceRight), keyEquivalent: "")
                moveRightItem.target = self
                menu.addItem(moveRightItem)
            }
        }

        menu.addItem(NSMenuItem.separator())

        let deleteItem = NSMenuItem(title: tr("刪除工作區…", "Delete Workspace…"), action: #selector(deleteWorkspaceFromMenu), keyEquivalent: "")
        deleteItem.target = self
        deleteItem.isEnabled = canDelete
        menu.addItem(deleteItem)

        if view.window != nil {
            let pointInView = view.convert(point, from: nil)
            menu.popUp(positioning: nil, at: pointInView, in: view)
        }
    }

    private func groupSubmenu(for workspace: Workspace) -> NSMenu {
        let menu = NSMenu()
        menu.addItem(ActionMenuItem(title: tr("不分組", "No Group"), isOn: workspace.group == nil) { [weak self] in
            self?.model.setWorkspaceGroup(id: workspace.id, group: nil)
        })
        let names = WorkspaceGroups.names(model.workspaces)
        if !names.isEmpty { menu.addItem(.separator()) }
        for name in names {
            menu.addItem(ActionMenuItem(title: name, isOn: workspace.group == name) { [weak self] in
                self?.model.setWorkspaceGroup(id: workspace.id, group: name)
            })
        }
        menu.addItem(.separator())
        menu.addItem(ActionMenuItem(title: tr("新增群組…", "New Group…")) { [weak self] in
            self?.present(TextDialog(title: tr("新增群組", "New Group"), placeholder: tr("群組名稱", "Group name"), confirm: tr("新增", "Add")) { [weak self] in
                self?.model.setWorkspaceGroup(id: workspace.id, group: $0)
            })
        })
        return menu
    }

    private func menu(forGroup name: String) -> NSMenu {
        let menu = NSMenu()
        menu.addItem(ActionMenuItem(title: tr("在群組中新增工作區", "New Workspace in Group")) { [weak self] in
            guard let self else { return }
            let id = self.model.createWorkspace(name: tr("未命名工作區", "Untitled Workspace"), colorId: .randomColor())
            self.scheduleWorkspaceInlineRename(for: id)
            self.model.setWorkspaceGroup(id: id, group: name)
        })
        menu.addItem(ActionMenuItem(title: tr("重新命名群組…", "Rename Group…")) { [weak self] in
            self?.present(TextDialog(title: tr("重新命名群組", "Rename Group"), value: name, placeholder: tr("群組名稱", "Group name")) { [weak self] in
                self?.model.renameGroup(name, to: $0)
            })
        })
        menu.addItem(.separator())
        for (title, offset) in [(tr("往上移", "Move Up"), -1), (tr("往下移", "Move Down"), 1)] where model.canMoveGroup(name, by: offset) {
            menu.addItem(ActionMenuItem(title: title) { [weak self] in self?.model.moveGroup(name, by: offset) })
        }
        menu.addItem(ActionMenuItem(title: tr("解散群組（保留工作區）", "Ungroup (Keeps Workspaces)")) { [weak self] in self?.model.dissolveGroup(name) })
        return menu
    }

    private func menu(forTag tag: String) -> NSMenu {
        let menu = NSMenu()
        menu.addItem(ActionMenuItem(title: tr("重新命名或合併標籤…", "Rename or Merge Tag…")) { [weak self] in
            guard let self else { return }
            let count = self.model.linkCount(withTag: tag)
            self.present(TextDialog(title: tr("重新命名「\(tag)」", "Rename “\(tag)”"), message: tr("會修改所有工作區共 \(count) 個書籤，下層標籤也會一起改。輸入已有的標籤名稱，就會合併成同一個。", "This changes " + plural(count, "bookmark") + " across all workspaces, including the tags below it. Type the name of an existing tag to merge the two."),
                                    value: tag, placeholder: tr("標籤名稱，例如 開發/前端", "Tag name, such as dev/web")) { [weak self] in
                self?.model.changeTag(tag, to: $0)
            })
        })
        menu.addItem(ActionMenuItem(title: tr("刪除標籤…", "Delete Tag…")) { [weak self] in
            guard let self else { return }
            let alert = NSAlert()
            alert.messageText = tr("要刪除標籤「\(tag)」嗎？", "Delete the tag “\(tag)”?")
            alert.informativeText = tr("會從所有工作區共 \(self.model.linkCount(withTag: tag)) 個書籤移除，包含下層標籤。書籤本身會保留，可以按 ⌘Z 還原。", "It is removed from " + plural(self.model.linkCount(withTag: tag), "bookmark") + " across all workspaces, including the tags below it. The bookmarks stay. You can undo this with ⌘Z.")
            alert.addButton(withTitle: tr("刪除標籤", "Delete Tag"))
            alert.addButton(withTitle: tr("取消", "Cancel"))
            if alert.runModal() == .alertFirstButtonReturn { self.model.changeTag(tag, to: nil) }
        })
        return menu
    }

    /// Whether ⌘Z belongs to text being typed. In the search field it undoes the last change to the bookmarks.
    var isEditingOtherText: Bool {
        guard let text = NSApp.keyWindow?.firstResponder as? NSTextView else { return false }
        return !text.isDescendant(of: searchField)
    }

    private func beginWorkspaceRename(_ id: UUID) {
        if isWide {
            sidebar.beginInlineRename(workspaceId: id)
        } else {
            workspaceSwitcher.beginInlineRename(workspaceId: id)
        }
    }

    @objc private func renameWorkspaceFromMenu() {
        beginWorkspaceRename(model.currentWorkspace.id)
    }

    @objc private func changeColorTo(_ sender: NSMenuItem) {
        guard let colorId = sender.representedObject as? WorkspaceColorId else { return }
        let workspace = model.currentWorkspace
        model.updateWorkspaceColor(id: workspace.id, colorId: colorId)
    }

    private func createColorPreviewImage(color: NSColor, size: CGFloat = 12) -> NSImage {
        let image = NSImage(size: NSSize(width: size, height: size))
        image.lockFocus()

        let rect = NSRect(x: 0, y: 0, width: size, height: size)
        let path = NSBezierPath(ovalIn: rect)
        color.setFill()
        path.fill()

        // Add subtle border
        let borderColor = Palette.hairline
        borderColor.setStroke()
        path.lineWidth = 1.5
        path.stroke()

        image.unlockFocus()
        return image
    }

    @objc private func deleteWorkspaceFromMenu() {
        let workspace = model.currentWorkspace
        let alert = NSAlert()
        alert.messageText = tr("刪除工作區", "Delete Workspace")
        alert.informativeText = tr("工作區和裡面的所有內容都會刪除，可以按 ⌘Z 還原。", "The workspace and everything in it are deleted. You can undo this with ⌘Z.")
        alert.addButton(withTitle: tr("刪除", "Delete"))
        alert.addButton(withTitle: tr("取消", "Cancel"))
        if alert.runModal() == .alertFirstButtonReturn {
            model.deleteWorkspace(id: workspace.id)
        }
    }

    @objc private func moveWorkspaceLeft() {
        let workspace = model.currentWorkspace
        model.moveWorkspace(id: workspace.id, direction: .left)
    }

    @objc private func moveWorkspaceRight() {
        let workspace = model.currentWorkspace
        model.moveWorkspace(id: workspace.id, direction: .right)
    }

    /// The workspace switcher view, exposed for swipe gesture exclusion.
    var workspaceSwitcherView: NSView { workspaceSwitcher }

    func navigateToPreviousWorkspace() {
        let workspaces = model.selectableWorkspaces
        if model.state.isSettingsSelected {
            return
        }
        let currentId = model.currentWorkspace.id
        guard let currentIndex = workspaces.firstIndex(where: { $0.id == currentId }) else { return }
        if currentIndex > 0 {
            let prevId = workspaces[currentIndex - 1].id
            model.selectWorkspace(id: prevId)
            workspaceSwitcher.scrollToWorkspace(id: prevId)
        } else {
            model.selectSettings()
            workspaceSwitcher.scrollToSettings()
        }
    }

    func navigateToNextWorkspace() {
        let workspaces = model.selectableWorkspaces
        if model.state.isSettingsSelected {
            guard let firstWorkspace = workspaces.first else { return }
            model.selectWorkspace(id: firstWorkspace.id)
            workspaceSwitcher.scrollToWorkspace(id: firstWorkspace.id)
            return
        }
        let currentId = model.currentWorkspace.id
        guard let currentIndex = workspaces.firstIndex(where: { $0.id == currentId }) else { return }
        if currentIndex < workspaces.count - 1 {
            let nextId = workspaces[currentIndex + 1].id
            model.selectWorkspace(id: nextId)
            workspaceSwitcher.scrollToWorkspace(id: nextId)
        }
    }

    func promptCreateWorkspace() {
        let workspaceId = model.createWorkspace(name: tr("未命名工作區", "Untitled Workspace"), colorId: .randomColor())
        scheduleWorkspaceInlineRename(for: workspaceId)
    }

    private func scheduleWorkspaceInlineRename(for workspaceId: UUID) {
        pendingWorkspaceRenameId = workspaceId
    }

    private func handlePendingWorkspaceRename() {
        guard let workspaceId = pendingWorkspaceRenameId else { return }
        pendingWorkspaceRenameId = nil

        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.beginWorkspaceRename(workspaceId)
        }
    }

    // MARK: - Node Management

    func createFolderAndBeginRename(parentId: UUID?) {
        if let parentId {
            model.setFolderExpanded(id: parentId, isExpanded: true)
        }
        let newId = model.addFolder(name: tr("未命名", "Untitled"), parentId: parentId)
        nodeListViewController.scheduleInlineRename(for: newId)
    }

    func createNoteAndBeginRename(parentId: UUID?) {
        if let parentId {
            model.setFolderExpanded(id: parentId, isExpanded: true)
        }
        let newId = model.addNote(title: tr("未命名", "Untitled"), parentId: parentId)
        nodeListViewController.scheduleInlineRename(for: newId)
    }

    func openNote(_ note: Note) {
        guard let url = noteServer?.editorURL(noteId: note.id) else { return }
        BrowserManager.open(url: url)
    }

    @objc func paste(_ sender: Any?) {
        pasteLink()
    }

    @objc private func pasteLink() {
        guard let pasted = NSPasteboard.general.string(forType: .string) else { return }
        let urls = extractUrls(from: pasted)
        if !urls.isEmpty {
            model.asOneChange(tr("加入書籤", "Add Bookmark")) { for url in urls {
                let linkId = model.addLink(urlString: url.absoluteString, title: titleForUrl(url), parentId: nil)
                fetchTitleForNewLink(id: linkId, url: url)
            } }
            return
        }
        let trimmed = pasted.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        model.addNote(title: tr("未命名", "Untitled"), parentId: nil, content: trimmed)
    }

    private func linkById(_ id: UUID) -> Link? {
        guard let node = model.nodeById(id), case .link(let link) = node else { return nil }
        return link
    }

    private func showScheduledRowMenu(linkId: UUID, event: NSEvent) {
        let menu = NSMenu()

        let openItem = NSMenuItem(title: tr("開啟連結", "Open Link"), action: #selector(scheduledRowOpen(_:)), keyEquivalent: "")
        openItem.target = self
        openItem.representedObject = linkId
        menu.addItem(openItem)

        menu.addItem(NSMenuItem.separator())

        let rescheduleItem = NSMenuItem(title: tr("重新排程", "Reschedule"), action: nil, keyEquivalent: "")
        let rescheduleSubmenu = NSMenu()
        for preset in SchedulePresets.all {
            let item = NSMenuItem(title: preset.label, action: #selector(scheduledRowReschedule(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = ScheduleMenuPayload(linkId: linkId, component: preset.component, value: preset.value)
            rescheduleSubmenu.addItem(item)
        }
        rescheduleItem.submenu = rescheduleSubmenu
        menu.addItem(rescheduleItem)

        menu.addItem(NSMenuItem.separator())

        let clearItem = NSMenuItem(title: tr("清除排程", "Clear Schedule"), action: #selector(scheduledRowClear(_:)), keyEquivalent: "")
        clearItem.target = self
        clearItem.representedObject = linkId
        menu.addItem(clearItem)

        NSMenu.popUpContextMenu(menu, with: event, for: scheduledLinksAccordion)
    }

    @objc private func scheduledRowOpen(_ sender: NSMenuItem) {
        guard let linkId = sender.representedObject as? UUID,
              let link = linkById(linkId) else { return }
        openLink(link)
    }

    @objc private func scheduledRowReschedule(_ sender: NSMenuItem) {
        guard let payload = sender.representedObject as? ScheduleMenuPayload,
              let date = SchedulePresets.date(component: payload.component, value: payload.value) else { return }
        model.scheduleLink(id: payload.linkId, at: date)
    }

    @objc private func scheduledRowClear(_ sender: NSMenuItem) {
        guard let linkId = sender.representedObject as? UUID else { return }
        model.cancelSchedule(id: linkId)
    }

    private func openLink(_ link: Link) {
        guard let url = URL(string: link.url) else { return }
        // A search result can belong to another workspace, which has its own browser.
        let workspace = model.openingWorkspace(forNodeId: link.id)
        BrowserManager.open(url: url, in: BrowserManager.target(for: workspace))
    }

    // MARK: - URL Utilities

    private func normalizedUrl(from input: String) -> URL? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let lower = trimmed.lowercased()

        if lower.hasPrefix("http://") || lower.hasPrefix("https://") {
            return URL(string: trimmed)
        }

        if lower.hasPrefix("localhost") {
            return URL(string: "http://\(trimmed)")
        }

        return nil
    }

    private func extractUrls(from text: String) -> [URL] {
        let pattern = #"(?i)\b(?:https?://[^\s<>"',;]+|localhost(?::\d+)?(?:/[^\s<>"',;]*)?)"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let range = NSRange(text.startIndex..., in: text)
        var urls: [URL] = []

        regex.enumerateMatches(in: text, range: range) { match, _, _ in
            guard let matchRange = match?.range,
                  let stringRange = Range(matchRange, in: text) else { return }
            let candidate = stripTrailingPunctuation(from: String(text[stringRange]))
            if let url = normalizedUrl(from: candidate) {
                urls.append(url)
            }
        }

        return urls
    }

    private func stripTrailingPunctuation(from value: String) -> String {
        var trimmed = value
        while let last = trimmed.last, ".,;:)]}?!".contains(last) {
            trimmed.removeLast()
        }
        return trimmed
    }

    private func titleForUrl(_ url: URL) -> String {
        if let host = url.host {
            return host
        }
        return url.absoluteString
    }

    func fetchTitleForNewLink(id: UUID, url: URL) {
        guard ["http", "https"].contains(url.scheme?.lowercased() ?? "") else { return }
        LinkTitleService.shared.fetchTitle(for: url, linkId: id) { [weak self] title in
            guard let self, let title else { return }
            _ = self.model.updateLinkTitleIfDefault(id: id, newTitle: title)
        }
    }

    @objc private func handleFaviconUpdate(_ notification: Notification) {
        guard let linkId = notification.userInfo?["linkId"] as? UUID,
              let path = notification.userInfo?["path"] as? String else { return }
        if model.pinnedLinkById(linkId) != nil {
            model.updatePinnedLinkFaviconPath(id: linkId, path: path)
        } else {
            model.updateLinkFaviconPath(id: linkId, path: path)
        }
    }

    // MARK: - Pinned Tabs

    private func showPinnedTabContextMenu(for linkId: UUID, at event: NSEvent) {
        let menu = NSMenu()
        let unpinItem = NSMenuItem(title: tr("取消釘選", "Unpin"), action: #selector(unpinTab(_:)), keyEquivalent: "")
        unpinItem.target = self
        unpinItem.representedObject = linkId
        menu.addItem(unpinItem)

        menu.addItem(NSMenuItem.separator())

        let changeIcon = NSMenuItem(title: tr("更換圖示…", "Change Icon…"), action: #selector(changePinnedTabIcon(_:)), keyEquivalent: "")
        changeIcon.target = self
        changeIcon.representedObject = linkId
        menu.addItem(changeIcon)

        NSMenu.popUpContextMenu(menu, with: event, for: pinnedTabsView)
    }

    @objc private func unpinTab(_ sender: NSMenuItem) {
        guard let linkId = sender.representedObject as? UUID else { return }
        model.unpinLink(id: linkId)
    }

    @objc private func changePinnedTabIcon(_ sender: NSMenuItem) {
        guard let linkId = sender.representedObject as? UUID,
              let link = model.pinnedLinkById(linkId) else { return }
        // Find the tile view for this pinned link
        let anchorView = pinnedTabsView.tileView(for: linkId) ?? pinnedTabsView
        showIconPicker(for: linkId, relativeTo: anchorView, hasCustomIcon: link.customIcon != nil, kind: .pinnedLink)
    }

    enum IconPickerKind {
        case link
        case pinnedLink
        case note
    }

    private func showIconPicker(for nodeId: UUID, relativeTo anchorView: NSView, hasCustomIcon: Bool, kind: IconPickerKind) {
        let popover = NSPopover()
        let pickerController = IconPickerPopoverController()
        pickerController.showRestoreButton = hasCustomIcon

        let applyIcon: (CustomIcon?) -> Void = { [weak self] icon in
            guard let self else { return }
            switch kind {
            case .link:
                self.model.setLinkCustomIcon(id: nodeId, icon: icon)
            case .pinnedLink:
                self.model.setPinnedLinkCustomIcon(id: nodeId, icon: icon)
            case .note:
                self.model.setNoteCustomIcon(id: nodeId, icon: icon)
            }
        }

        pickerController.onIconSelected = { [weak popover] icon in
            applyIcon(icon)
            popover?.close()
        }

        pickerController.onRestoreFavicon = { [weak popover] in
            applyIcon(nil)
            popover?.close()
        }

        pickerController.onFaviconPathSelected = { [weak popover] path in
            applyIcon(.cachedFavicon(path))
            popover?.close()
        }

        popover.contentViewController = pickerController
        popover.contentSize = NSSize(width: 280, height: 320)
        popover.behavior = .transient
        popover.show(relativeTo: anchorView.bounds, of: anchorView, preferredEdge: .minY)
    }

    // MARK: - Bulk Operations

    private func handleBulkCopyLinks(_ nodeIds: [UUID]) {
        let nodes = nodeIds.compactMap { id in
            model.nodeById(id)
        }
        let urls = nodes.compactMap { node -> String? in
            if case .link(let link) = node {
                return link.url
            }
            return nil
        }

        guard !urls.isEmpty else { return }

        let joined = urls.joined(separator: "\n")
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(joined, forType: .string)
    }
}

// MARK: - SwipeGestureServiceDelegate

extension MainViewController: SwipeGestureServiceDelegate {

    func swipeGestureDidBegin(_ service: SwipeGestureService) {
        guard !isSwipeAnimating else { return }
        workspaceContentStack.layer?.removeAllAnimations()
        removeSwipePreview()
    }

    func swipeGestureDidUpdate(_ service: SwipeGestureService, translationX: CGFloat) {
        guard !isSwipeAnimating else { return }
        guard let layer = workspaceContentStack.layer else { return }

        let canGoRight = canNavigatePrevious()  // finger right = previous
        let canGoLeft = canNavigateNext()        // finger left = next

        var clampedX = translationX
        // Apply rubber-band dampening if no adjacent workspace in that direction
        if translationX > 0 && !canGoRight {
            clampedX = translationX * 0.7
        } else if translationX < 0 && !canGoLeft {
            clampedX = translationX * 0.7
        }

        // Capture preview snapshot on first significant movement
        let direction: SwipeDirection = translationX > 0 ? .right : .left
        if swipePreviewSnapshot == nil || swipePreviewDirection != direction {
            capturePreviewSnapshot(for: direction)
        }

        // Show/update preview of adjacent workspace
        updateSwipePreview(translationX: clampedX, direction: direction)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.transform = CATransform3DMakeTranslation(clampedX, 0, 0)
        CATransaction.commit()
    }

    func swipeGestureDidComplete(_ service: SwipeGestureService, direction: SwipeDirection) {
        guard !isSwipeAnimating else { return }
        guard let layer = workspaceContentStack.layer else { return }

        let containerWidth = swipeClipContainer.bounds.width
        let containerHeight = swipeClipContainer.bounds.height

        // Determine if we can actually navigate
        let canNavigate: Bool
        switch direction {
        case .right: canNavigate = canNavigatePrevious()
        case .left: canNavigate = canNavigateNext()
        }

        guard canNavigate else {
            animateSpringBounce()
            return
        }

        isSwipeAnimating = true

        // Save current color so applyWorkspaceStyling can animate the transition
        let currentBgColor: NSColor
        if model.state.isSettingsSelected {
            currentBgColor = ThemeConstants.Colors.settingsBackground
        } else {
            currentBgColor = model.currentWorkspace.colorId.windowColor
        }

        // --- Snapshot-based animation ---
        // Capture a snapshot of the current workspace content at its current drag position
        let currentSnapshotView = NSView(frame: NSRect(x: 0, y: 0, width: containerWidth, height: containerHeight))
        currentSnapshotView.wantsLayer = true
        let contentBounds = workspaceContentStack.bounds
        if let bitmap = workspaceContentStack.bitmapImageRepForCachingDisplay(in: contentBounds) {
            workspaceContentStack.cacheDisplay(in: contentBounds, to: bitmap)
            let image = NSImage(size: contentBounds.size)
            image.addRepresentation(bitmap)
            let imageView = NSImageView(frame: NSRect(x: 0, y: 0, width: containerWidth, height: containerHeight))
            imageView.imageScaling = .scaleNone
            imageView.imageAlignment = .alignTopLeft
            imageView.image = image
            currentSnapshotView.addSubview(imageView)
        }

        // Build the incoming snapshot from the already-captured preview
        let incomingSnapshotView = NSView(frame: NSRect(x: 0, y: 0, width: containerWidth, height: containerHeight))
        incomingSnapshotView.wantsLayer = true
        if let previewImage = swipePreviewSnapshot {
            let imageView = NSImageView(frame: NSRect(x: 0, y: 0, width: containerWidth, height: containerHeight))
            imageView.imageScaling = .scaleNone
            imageView.imageAlignment = .alignTopLeft
            imageView.image = previewImage
            incomingSnapshotView.addSubview(imageView)
        }

        // Capture current drag offset before resetting
        let currentOffset = layer.presentation()?.transform.m41 ?? layer.transform.m41
        let slideOffX: CGFloat = direction == .right ? containerWidth : -containerWidth
        let incomingStartX: CGFloat = direction == .right ? currentOffset - containerWidth : currentOffset + containerWidth

        // Remove the drag preview and reset the real content layer
        removeSwipePreview()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.transform = CATransform3DIdentity
        CATransaction.commit()

        // Hide the real content and place snapshots in the clip container
        workspaceContentStack.isHidden = true

        currentSnapshotView.frame.origin.x = currentOffset
        incomingSnapshotView.frame.origin.x = incomingStartX
        swipeClipContainer.addSubview(currentSnapshotView)
        swipeClipContainer.addSubview(incomingSnapshotView)

        // Animate both snapshots: current slides out, incoming slides in
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = ThemeConstants.Animation.durationNormal
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            context.allowsImplicitAnimation = true
            currentSnapshotView.animator().frame.origin.x = slideOffX
            incomingSnapshotView.animator().frame.origin.x = 0
        }, completionHandler: { [weak self] in
            guard let self else { return }

            // Remove snapshots
            currentSnapshotView.removeFromSuperview()
            incomingSnapshotView.removeFromSuperview()

            // Set the from-color so reloadData → applyWorkspaceStyling animates the color
            self.swipeColorAnimationFromColor = currentBgColor

            // Suppress collection view animations — we already animated via snapshots
            self.suppressNodeAnimations = true

            // Suppress async onChange to prevent extra reload
            let savedOnChange = self.model.onChange
            self.model.onChange = nil

            // Switch workspace
            switch direction {
            case .right: self.navigateToPreviousWorkspace()
            case .left: self.navigateToNextWorkspace()
            }

            // Synchronously update UI with new workspace data
            self.reloadData()

            // Restore onChange for future state changes
            self.model.onChange = savedOnChange

            // Show the real content (now displaying new workspace)
            self.workspaceContentStack.isHidden = false
            self.suppressNodeAnimations = false
            self.isSwipeAnimating = false
        })
    }

    func swipeGestureDidCancel(_ service: SwipeGestureService) {
        animateSnapBack()
    }

    // MARK: - Swipe Helpers

    private func canNavigatePrevious() -> Bool {
        // Swipe disabled from/to settings — only between workspaces
        if model.state.isSettingsSelected { return false }
        let workspaces = model.selectableWorkspaces
        guard let currentIndex = workspaces.firstIndex(where: { $0.id == model.currentWorkspace.id }) else { return false }
        return currentIndex > 0
    }

    private func canNavigateNext() -> Bool {
        // Swipe disabled from/to settings — only between workspaces
        if model.state.isSettingsSelected { return false }
        let workspaces = model.selectableWorkspaces
        guard let currentIndex = workspaces.firstIndex(where: { $0.id == model.currentWorkspace.id }) else { return false }
        return currentIndex < workspaces.count - 1
    }

    private func animateSnapBack() {
        guard let layer = workspaceContentStack.layer else { return }
        isSwipeAnimating = true

        let containerWidth = swipeClipContainer.bounds.width
        let containerHeight = swipeClipContainer.bounds.height
        let currentOffset = layer.presentation()?.transform.m41 ?? layer.transform.m41

        // Capture snapshot of current workspace content
        let contentSnapshotView = NSView(frame: NSRect(x: 0, y: 0, width: containerWidth, height: containerHeight))
        contentSnapshotView.wantsLayer = true
        let contentBounds = workspaceContentStack.bounds
        if let bitmap = workspaceContentStack.bitmapImageRepForCachingDisplay(in: contentBounds) {
            workspaceContentStack.cacheDisplay(in: contentBounds, to: bitmap)
            let image = NSImage(size: contentBounds.size)
            image.addRepresentation(bitmap)
            let imageView = NSImageView(frame: NSRect(x: 0, y: 0, width: containerWidth, height: containerHeight))
            imageView.imageScaling = .scaleNone
            imageView.imageAlignment = .alignTopLeft
            imageView.image = image
            contentSnapshotView.addSubview(imageView)
        }

        // Build snapshot of adjacent workspace preview
        let previewSnapshotView = NSView(frame: NSRect(x: 0, y: 0, width: containerWidth, height: containerHeight))
        previewSnapshotView.wantsLayer = true
        if let previewImage = swipePreviewSnapshot {
            let imageView = NSImageView(frame: NSRect(x: 0, y: 0, width: containerWidth, height: containerHeight))
            imageView.imageScaling = .scaleNone
            imageView.imageAlignment = .alignTopLeft
            imageView.image = previewImage
            previewSnapshotView.addSubview(imageView)
        }

        // Reset real content and remove preview
        removeSwipePreview()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.transform = CATransform3DIdentity
        CATransaction.commit()
        workspaceContentStack.isHidden = true

        // Position snapshots at current visual positions
        contentSnapshotView.frame.origin.x = currentOffset
        let previewStartX: CGFloat = currentOffset > 0
            ? currentOffset - containerWidth  // preview is to the left
            : currentOffset + containerWidth   // preview is to the right
        previewSnapshotView.frame.origin.x = previewStartX

        swipeClipContainer.addSubview(previewSnapshotView)
        swipeClipContainer.addSubview(contentSnapshotView)

        // Animate: content slides back to origin, preview slides off-screen
        let previewEndX: CGFloat = currentOffset > 0 ? -containerWidth : containerWidth
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = ThemeConstants.Animation.durationFast
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            context.allowsImplicitAnimation = true
            contentSnapshotView.animator().frame.origin.x = 0
            previewSnapshotView.animator().frame.origin.x = previewEndX
        }, completionHandler: { [weak self] in
            contentSnapshotView.removeFromSuperview()
            previewSnapshotView.removeFromSuperview()
            self?.workspaceContentStack.isHidden = false
            self?.isSwipeAnimating = false
        })
    }

    /// Spring bounce used when swiping at an edge with no adjacent workspace.
    private func animateSpringBounce() {
        guard let layer = workspaceContentStack.layer else { return }
        isSwipeAnimating = true

        let spring = CASpringAnimation(keyPath: "transform.translation.x")
        spring.fromValue = layer.transform.m41
        spring.toValue = 0
        spring.mass = 1.0
        spring.stiffness = 400
        spring.damping = 22
        spring.initialVelocity = 0
        spring.duration = spring.settlingDuration
        spring.isRemovedOnCompletion = false
        spring.fillMode = .forwards

        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            layer.removeAnimation(forKey: "springBounce")
            layer.transform = CATransform3DIdentity
            self?.isSwipeAnimating = false
            self?.removeSwipePreview()
        }
        layer.add(spring, forKey: "springBounce")
        CATransaction.commit()
    }

    // MARK: - Swipe Preview

    private func adjacentWorkspace(for direction: SwipeDirection) -> Workspace? {
        // Swipe only between workspaces, not to/from settings
        if model.state.isSettingsSelected { return nil }
        let workspaces = model.selectableWorkspaces
        guard let currentIndex = workspaces.firstIndex(where: { $0.id == model.currentWorkspace.id }) else { return nil }
        switch direction {
        case .right:
            return currentIndex > 0 ? workspaces[currentIndex - 1] : nil
        case .left:
            return currentIndex < workspaces.count - 1 ? workspaces[currentIndex + 1] : nil
        }
    }

    /// Captures a bitmap snapshot of the adjacent workspace's content by temporarily
    /// switching the model and rendering the content views (without animations).
    private func capturePreviewSnapshot(for direction: SwipeDirection) {
        swipePreviewSnapshot = nil
        swipePreviewDirection = direction

        guard let nextWorkspace = adjacentWorkspace(for: direction) else { return }

        let currentId = model.currentWorkspace.id

        // Suppress onChange to prevent external UI updates
        let savedOnChange = model.onChange
        model.onChange = nil

        // Switch to the adjacent workspace and update views without animation
        model.selectWorkspace(id: nextWorkspace.id)
        pinnedTabsView.update(pinnedLinks: nextWorkspace.pinnedLinks)
        scheduledLinksAccordion.update(entries: model.scheduledLinks(in: nextWorkspace.id))
        let filteredNodes = searchCoordinator.filter(nodes: ScheduledLinkFiltering.hideScheduled(nextWorkspace.items))
        nodeListViewController.reloadData(with: filteredNodes, shared: sharedSection, forceExpand: false, animated: false)

        // Force layout so the views render with new data
        workspaceContentStack.layoutSubtreeIfNeeded()

        // Capture bitmap
        let bounds = workspaceContentStack.bounds
        if let bitmap = workspaceContentStack.bitmapImageRepForCachingDisplay(in: bounds) {
            workspaceContentStack.cacheDisplay(in: bounds, to: bitmap)
            let image = NSImage(size: bounds.size)
            image.addRepresentation(bitmap)
            swipePreviewSnapshot = image
        }

        // Restore original workspace and content without animation
        model.selectWorkspace(id: currentId)
        let currentWorkspace = model.currentWorkspace
        pinnedTabsView.update(pinnedLinks: currentWorkspace.pinnedLinks)
        scheduledLinksAccordion.update(entries: model.scheduledLinks(in: currentWorkspace.id))
        let currentNodes = searchCoordinator.filter(nodes: ScheduledLinkFiltering.hideScheduled(currentWorkspace.items))
        nodeListViewController.reloadData(with: currentNodes, shared: sharedSection, elsewhere: matchesElsewhere, forceExpand: searchCoordinator.isSearchActive, animated: false)
        workspaceContentStack.layoutSubtreeIfNeeded()

        // Restore onChange
        model.onChange = savedOnChange
    }

    private func updateSwipePreview(translationX: CGFloat, direction: SwipeDirection) {
        let containerWidth = swipeClipContainer.bounds.width
        let containerHeight = swipeClipContainer.bounds.height

        if swipePreviewView == nil {
            let preview = NSView()
            preview.wantsLayer = true
            swipeClipContainer.addSubview(preview, positioned: .below, relativeTo: workspaceContentStack)
            swipePreviewView = preview
        }

        guard let preview = swipePreviewView else { return }

        preview.layer?.backgroundColor = Palette.surface.cgColor

        // Position preview adjacent to the sliding content
        if translationX > 0 {
            preview.frame = NSRect(x: translationX - containerWidth, y: 0, width: containerWidth, height: containerHeight)
        } else {
            preview.frame = NSRect(x: containerWidth + translationX, y: 0, width: containerWidth, height: containerHeight)
        }

        // Add or update the content snapshot image view
        let imageView: NSImageView
        if let existing = preview.subviews.first(where: { $0 is NSImageView }) as? NSImageView {
            imageView = existing
        } else {
            imageView = NSImageView()
            imageView.imageScaling = .scaleNone
            imageView.imageAlignment = .alignTopLeft
            preview.addSubview(imageView)
        }
        imageView.image = swipePreviewSnapshot
        imageView.frame = NSRect(x: 0, y: 0, width: containerWidth, height: containerHeight)
    }

    private func removeSwipePreview() {
        swipePreviewView?.removeFromSuperview()
        swipePreviewView = nil
        swipePreviewSnapshot = nil
        swipePreviewDirection = nil
    }
}
