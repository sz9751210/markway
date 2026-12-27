//
//  NodeListViewController.swift
//  Arcmark
//

import AppKit

/// Manages the node list collection view, including drag-drop and context menus
@MainActor
final class NodeListViewController: NSViewController {

    // MARK: - Properties

    fileprivate let collectionView = ContextMenuCollectionView()
    let scrollView = OverlayScrollView()
    private let topShadowView = NSView()
    private let bottomShadowView = NSView()
    private let dropIndicator = DropIndicatorView()
    private var listMetrics: ListMetrics { shownLayout == .compact ? .compact : ListMetrics() }
    /// The layout on screen, which differs from the workspace's own while searching.
    private var shownLayout = BookmarkLayout.list
    private let contextMenu = NSMenu()

    private var visibleRows: [NodeListRow] = []
    private var contextIndexPath: IndexPath?
    private var isDraggingItems = false
    private var pendingInsertedIds: Set<UUID> = []
    private let rowAnimationDuration: TimeInterval = 0.16
    private let rowAnimationOffset: CGFloat = 10

    // Multi-selection support
    fileprivate(set) var selectedNodeIds: Set<UUID> = []
    fileprivate var isBulkContextMenu = false

    /// The row that Enter opens, moved with the arrow keys from the search field.
    private var highlightedId: UUID?
    private let emptyState = EmptyStateView()
    /// Rows that name another workspace above its search results.
    private var otherWorkspaceIds: Set<UUID> = []
    private var drawnColor: WorkspaceColorId?

    // Inline rename support
    private weak var inlineRenameItem: NodeCollectionViewItem?
    var inlineRenameNodeId: UUID?
    private var pendingInlineRenameId: UUID?
    private var suppressNextSelection = false

    // Callbacks
    var onNodeSelected: ((UUID) -> Void)?
    var onFolderToggled: ((UUID, Bool) -> Void)?
    /// The last value tells whether it goes to the shared bookmarks.
    var onNodeMoved: ((UUID, UUID?, Int, Bool) -> Void)?
    var onNodeDeleted: ((UUID) -> Void)?
    var onNodeRenamed: ((UUID, String) -> Void)?
    var onNodeMovedToWorkspace: ((UUID, UUID) -> Void)?
    var onBulkNodesMovedToWorkspace: (([UUID], UUID) -> Void)?
    var onBulkNodesGrouped: (([UUID], String) -> UUID?)?
    var onBulkNodesCopied: (([UUID]) -> Void)?
    var onBulkNodesDeleted: (([UUID]) -> Void)?
    var onNewFolderRequested: ((UUID?) -> Void)?
    var onNewNoteRequested: ((UUID?) -> Void)?
    var onLinkUrlEdited: ((UUID, String) -> Void)?
    var onOpenFolderLinks: ((UUID) -> Void)?
    var onBulkOpenLinks: (([UUID]) -> Void)?
    var onPinLink: ((UUID) -> Void)?
    var canPinLink: (() -> Bool)?
    var onChangeIconRequested: ((UUID, NSView) -> Void)?
    var onLinkScheduled: ((UUID, Date) -> Void)?
    var onLinkScheduleCleared: ((UUID) -> Void)?
    var onEditTags: ((UUID) -> Void)?
    var onEditUrlRequested: ((Link) -> Void)?
    var onAddTags: (([UUID]) -> Void)?
    var onOpenLinkIn: ((UUID, BrowserTarget) -> Void)?
    var onShowWorkspace: ((UUID) -> Void)?

    // Data provider closure
    var nodeProvider: (() -> [Node])?
    var workspacesProvider: (() -> [Workspace])?
    var onManageShared: (() -> Void)?
    var onAllFoldersExpanded: ((Bool) -> Void)?
    var currentWorkspaceIdProvider: (() -> UUID?)?
    var findNodeById: ((UUID) -> Node?)?
    var findNodeLocation: ((UUID) -> NodeLocation?)?

    // State
    var isSearchActive: Bool = false
    var bookmarkLayout = BookmarkLayout.list
    var onLayoutChosen: ((BookmarkLayout) -> Void)?
    var workspaceColor: WorkspaceColorId = .defaultColor() {
        didSet {
            updateShadows()
        }
    }

    // MARK: - Initialization

    override init(nibName nibNameOrNil: NSNib.Name?, bundle nibBundleOrNil: Bundle?) {
        super.init(nibName: nibNameOrNil, bundle: nibBundleOrNil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    // MARK: - Lifecycle

    override func loadView() {
        let view = NSView()
        self.view = view
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        setupCollectionView()
        setupScrollView()
        setupNotifications()
    }

    // MARK: - Setup

    private func setupCollectionView() {
        collectionView.translatesAutoresizingMaskIntoConstraints = true
        collectionView.autoresizingMask = [.width, .height]
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.isSelectable = true
        collectionView.wantsLayer = true
        collectionView.backgroundColors = [.clear]
        collectionView.collectionViewLayout = ListFlowLayout(metrics: listMetrics)
        collectionView.register(NodeCollectionViewItem.self, forItemWithIdentifier: NodeCollectionViewItem.identifier)
        collectionView.registerForDraggedTypes([nodePasteboardType])
        collectionView.setDraggingSourceOperationMask(.move, forLocal: true)

        collectionView.onContextRequest = { [weak self] indexPath in
            self?.contextIndexPath = indexPath
        }
        collectionView.onDragExit = { [weak self] in
            self?.hideDropIndicator()
        }
        collectionView.onBackgroundClick = { [weak self] in
            self?.clearSelections()
        }
        collectionView.parentViewController = self

        dropIndicator.isHidden = true
        collectionView.addSubview(dropIndicator)

        contextMenu.delegate = self
        collectionView.menu = contextMenu
    }

    private func setupScrollView() {
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.documentView = collectionView
        scrollView.hasVerticalScroller = true
        scrollView.drawsBackground = false
        scrollView.scrollerStyle = .overlay
        collectionView.frame = scrollView.bounds
        scrollView.contentView.postsBoundsChangedNotifications = true

        view.addSubview(scrollView)
        emptyState.isHidden = true
        emptyState.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(emptyState)

        // Setup shadow views
        topShadowView.translatesAutoresizingMaskIntoConstraints = false
        topShadowView.wantsLayer = true
        bottomShadowView.translatesAutoresizingMaskIntoConstraints = false
        bottomShadowView.wantsLayer = true

        view.addSubview(topShadowView)
        view.addSubview(bottomShadowView)

        NSLayoutConstraint.activate([
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: view.topAnchor),
            emptyState.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyState.widthAnchor.constraint(lessThanOrEqualTo: view.widthAnchor, constant: -24),
            emptyState.topAnchor.constraint(equalTo: view.topAnchor, constant: 72),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            topShadowView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            topShadowView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            topShadowView.topAnchor.constraint(equalTo: view.topAnchor),
            topShadowView.heightAnchor.constraint(equalToConstant: ThemeConstants.Sizing.scrollShadowHeight),

            bottomShadowView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            bottomShadowView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            bottomShadowView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            bottomShadowView.heightAnchor.constraint(equalToConstant: ThemeConstants.Sizing.scrollShadowHeight)
        ])

        updateShadows()
    }

    private func setupNotifications() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleScrollBoundsChanged),
            name: NSView.boundsDidChangeNotification,
            object: scrollView.contentView
        )
    }

    // MARK: - Public Methods

    /// Reloads the collection view with new visible rows
    /// `elsewhere` holds search results from other workspaces, listed below under each one's name.
    /// `shared` is the section of bookmarks that every workspace lists.
    func reloadData(with nodes: [Node], shared: SharedSection? = nil, elsewhere: [WorkspaceMatches] = [], forceExpand: Bool, animated: Bool = true) {
        var newRows = buildVisibleRows(nodes: nodes, depth: 0, forceExpand: forceExpand)
        let isRestyled = drawnColor != workspaceColor
        drawnColor = workspaceColor
        if let shared {
            let header = Folder(id: Workspace.sharedId, name: tr("共用", "Shared"), children: shared.nodes, isExpanded: shared.isExpanded)
            newRows += buildVisibleRows(nodes: [.folder(header)], depth: 0, forceExpand: forceExpand).map {
                NodeListRow(node: $0.node, depth: $0.depth, isShared: true)
            }
        }
        otherWorkspaceIds = Set(elsewhere.map(\.id))
        for matches in elsewhere {
            let header = Folder(id: matches.id, name: tr("在「\(matches.name)」", "In “\(matches.name)”"), children: matches.nodes, isExpanded: true)
            newRows += buildVisibleRows(nodes: [.folder(header)], depth: 0, forceExpand: true).map {
                NodeListRow(node: $0.node, depth: $0.depth, otherWorkspaceId: matches.id)
            }
        }
        emptyState.show(isSearching: isSearchActive, isShared: currentWorkspaceIdProvider?() == Workspace.sharedId)
        emptyState.isHidden = !newRows.isEmpty
        if !newRows.contains(where: { $0.id == highlightedId && $0.canOpen }) || !isSearchActive {
            // While searching, Enter opens the first result.
            highlightedId = isSearchActive ? newRows.first(where: \.canOpen)?.id : nil
        }

        // Search results need the address and the workspace, which tiles have no room for.
        let layout = isSearchActive && bookmarkLayout == .grid ? .list : bookmarkLayout
        if layout != shownLayout {
            // Emptied first, so the new layout never meets the old rows.
            visibleRows = []
            collectionView.reloadData()
            shownLayout = layout
            collectionView.collectionViewLayout = layout == .grid ? makeGridLayout() : ListFlowLayout(metrics: listMetrics)
            visibleRows = newRows
            collectionView.reloadData()
            handlePendingInlineRename()
            return
        }

        if !animated {
            visibleRows = newRows
            collectionView.reloadData()
            return
        }

        let oldIds = Set(visibleRows.map(\.id))
        applyVisibleRows(newRows)
        if isRestyled {
            // Shared rows stay in place between workspaces, but show the current one's color.
            for (index, row) in newRows.enumerated() where row.isShared && oldIds.contains(row.id) {
                guard let item = collectionView.item(at: IndexPath(item: index, section: 0)) as? NodeCollectionViewItem,
                      !item.isInlineRenaming else { continue }
                configure(item, for: row)
            }
        }
        // Opening a folder inserts rows without redrawing the folder's own row.
        for item in collectionView.visibleItems() {
            guard let item = item as? NodeCollectionViewItem, let id = item.folderId,
                  case .folder(let folder)? = newRows.first(where: { $0.id == id })?.node else { continue }
            item.updateFolder(count: folder.children.count, isExpanded: folder.isExpanded || forceExpand)
        }
        handlePendingInlineRename()
    }

    private func makeGridLayout() -> GridLayout {
        let layout = GridLayout()
        layout.items = { [weak self] in
            self?.visibleRows.map { GridLayout.Item(isFolder: !$0.canOpen, depth: $0.depth) } ?? []
        }
        return layout
    }

    func redrawRows() {
        cancelInlineRename()
        collectionView.reloadData()
    }

    func moveHighlight(by offset: Int) {
        let candidates = visibleRows.indices.filter { visibleRows[$0].canOpen }
        guard !candidates.isEmpty else { return }
        let position = candidates.firstIndex { visibleRows[$0].id == highlightedId }
        let next = position.map { min(max($0 + offset, 0), candidates.count - 1) } ?? 0
        let changed = [position.map { candidates[$0] }, candidates[next]].compactMap { $0 }
        highlightedId = visibleRows[candidates[next]].id
        collectionView.reloadItems(at: Set(changed.map { IndexPath(item: $0, section: 0) }))
        let frame = collectionView.layoutAttributesForItem(at: IndexPath(item: candidates[next], section: 0))?.frame
        if let frame { collectionView.scrollToVisible(frame.insetBy(dx: 0, dy: -listMetrics.rowHeight)) }
    }

    func openHighlighted() {
        if let highlightedId { onNodeSelected?(highlightedId) }
    }

    /// Clears all selections
    func clearSelections() {
        guard !selectedNodeIds.isEmpty else { return }
        selectedNodeIds.removeAll()
        reloadVisibleSelection()
    }

    /// Schedules inline rename for a node
    func scheduleInlineRename(for nodeId: UUID) {
        pendingInlineRenameId = nodeId
    }

    /// Cancels any in-progress inline rename
    func cancelInlineRename() {
        if let item = inlineRenameItem {
            item.cancelInlineRename()
        } else {
            clearInlineRenameState()
        }
    }

    // MARK: - Private Methods

    override func viewDidLayout() {
        super.viewDidLayout()
        updateShadows()
    }

    @objc private func handleScrollBoundsChanged() {
        updateShadows()
        for item in collectionView.visibleItems() {
            (item as? NodeCollectionViewItem)?.refreshHoverState()
        }
    }

    private func updateShadows() {
        let clipView = scrollView.contentView
        let visibleRect = clipView.documentVisibleRect
        let contentHeight = collectionView.bounds.height

        let canScrollUp = visibleRect.origin.y > 0
        let canScrollDown = visibleRect.origin.y + visibleRect.height < contentHeight

        let baseColor = Palette.surface
        let shadowOpacity = ThemeConstants.Opacity.full

        if canScrollUp {
            let topGradient = CAGradientLayer()
            topGradient.frame = topShadowView.bounds
            topGradient.colors = [
                baseColor.withAlphaComponent(0.0).cgColor,
                baseColor.withAlphaComponent(shadowOpacity).cgColor
            ]
            topGradient.startPoint = CGPoint(x: 0.5, y: 0)
            topGradient.endPoint = CGPoint(x: 0.5, y: 1)
            topShadowView.layer?.sublayers?.forEach { $0.removeFromSuperlayer() }
            topShadowView.layer?.addSublayer(topGradient)
            topShadowView.isHidden = false
        } else {
            topShadowView.isHidden = true
        }

        if canScrollDown {
            let bottomGradient = CAGradientLayer()
            bottomGradient.frame = bottomShadowView.bounds
            bottomGradient.colors = [
                baseColor.withAlphaComponent(shadowOpacity).cgColor,
                baseColor.withAlphaComponent(0.0).cgColor
            ]
            bottomGradient.startPoint = CGPoint(x: 0.5, y: 0)
            bottomGradient.endPoint = CGPoint(x: 0.5, y: 1)
            bottomShadowView.layer?.sublayers?.forEach { $0.removeFromSuperlayer() }
            bottomShadowView.layer?.addSublayer(bottomGradient)
            bottomShadowView.isHidden = false
        } else {
            bottomShadowView.isHidden = true
        }
    }

    fileprivate func row(at indexPath: IndexPath) -> NodeListRow? {
        guard indexPath.item >= 0, indexPath.item < visibleRows.count else { return nil }
        return visibleRows[indexPath.item]
    }

    private func buildVisibleRows(nodes: [Node], depth: Int, forceExpand: Bool) -> [NodeListRow] {
        var rows: [NodeListRow] = []
        for node in nodes {
            rows.append(NodeListRow(node: node, depth: depth))
            if case .folder(let folder) = node, folder.isExpanded || forceExpand {
                rows.append(contentsOf: buildVisibleRows(nodes: folder.children, depth: depth + 1, forceExpand: forceExpand))
            }
        }
        return rows
    }

    private func applyVisibleRows(_ newRows: [NodeListRow]) {
        if isSearchActive || shownLayout == .grid || collectionView.window == nil {
            visibleRows = newRows
            collectionView.reloadData()
            return
        }

        let oldRows = visibleRows
        let oldIds = oldRows.map { $0.id }
        let newIds = newRows.map { $0.id }
        let oldSet = Set(oldIds)
        let newSet = Set(newIds)

        // The animation below only knows added and removed rows, not rows that also changed places.
        if oldSet == newSet || oldIds.filter(newSet.contains) != newIds.filter(oldSet.contains) {
            visibleRows = newRows
            collectionView.reloadData()
            return
        }

        var deletedIndexPaths: [IndexPath] = []
        for (index, row) in oldRows.enumerated() where !newSet.contains(row.id) {
            deletedIndexPaths.append(IndexPath(item: index, section: 0))
        }

        var insertedIndexPaths: [IndexPath] = []
        for (index, row) in newRows.enumerated() where !oldSet.contains(row.id) {
            insertedIndexPaths.append(IndexPath(item: index, section: 0))
        }

        let deletionSnapshots = makeDeletionSnapshots(for: deletedIndexPaths)

        performListUpdates(
            newRows: newRows,
            insertedIndexPaths: insertedIndexPaths,
            deletedIndexPaths: deletedIndexPaths
        )
        animateDeletionSnapshots(deletionSnapshots)
    }

    private func performListUpdates(newRows: [NodeListRow],
                                    insertedIndexPaths: [IndexPath],
                                    deletedIndexPaths: [IndexPath]) {
        pendingInsertedIds = Set(insertedIndexPaths.compactMap { indexPath in
            guard indexPath.item < newRows.count else { return nil }
            return newRows[indexPath.item].id
        })
        visibleRows = newRows
        collectionView.performBatchUpdates({
            if !deletedIndexPaths.isEmpty {
                collectionView.deleteItems(at: Set(deletedIndexPaths))
            }
            if !insertedIndexPaths.isEmpty {
                collectionView.insertItems(at: Set(insertedIndexPaths))
            }
        }, completionHandler: nil)
    }

    private func makeDeletionSnapshots(for indexPaths: [IndexPath]) -> [NSImageView] {
        var snapshots: [NSImageView] = []
        for indexPath in indexPaths {
            guard let item = collectionView.item(at: indexPath) else { continue }
            let view = item.view
            guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { continue }
            view.cacheDisplay(in: view.bounds, to: rep)
            let image = NSImage(size: view.bounds.size)
            image.addRepresentation(rep)
            let frame = view.convert(view.bounds, to: collectionView)
            let imageView = NSImageView(frame: frame)
            imageView.image = image
            imageView.imageScaling = .scaleAxesIndependently
            collectionView.addSubview(imageView)
            view.alphaValue = 0
            snapshots.append(imageView)
        }
        return snapshots
    }

    private func animateDeletionSnapshots(_ snapshots: [NSImageView]) {
        guard !snapshots.isEmpty else { return }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = rowAnimationDuration
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            context.allowsImplicitAnimation = true
            for snapshot in snapshots {
                let finalOrigin = NSPoint(x: snapshot.frame.origin.x, y: snapshot.frame.origin.y - rowAnimationOffset)
                snapshot.animator().setFrameOrigin(finalOrigin)
                snapshot.animator().alphaValue = 0
            }
        } completionHandler: {
            DispatchQueue.main.async {
                for snapshot in snapshots {
                    snapshot.removeFromSuperview()
                }
            }
        }
    }

    private func animateInsert(item: NSCollectionViewItem) {
        let view = item.view
        view.wantsLayer = true
        let finalOrigin = view.frame.origin
        view.alphaValue = 0
        view.frame.origin = NSPoint(x: finalOrigin.x, y: finalOrigin.y - rowAnimationOffset)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = rowAnimationDuration
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            context.allowsImplicitAnimation = true
            view.animator().setFrameOrigin(finalOrigin)
            view.animator().alphaValue = 1
        }
    }

    private func handlePendingInlineRename() {
        guard let nodeId = pendingInlineRenameId else { return }
        guard let index = visibleRows.firstIndex(where: { $0.id == nodeId }) else { return }
        let indexPath = IndexPath(item: index, section: 0)
        pendingInlineRenameId = nil

        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.collectionView.scrollToItems(at: [indexPath], scrollPosition: .centeredVertically)
            if self.collectionView.item(at: indexPath) is NodeCollectionViewItem {
                self.beginInlineRename(nodeId: nodeId, indexPath: indexPath)
            } else {
                self.pendingInlineRenameId = nodeId
            }
        }
    }

    private func beginInlineRename(nodeId: UUID, indexPath: IndexPath) {
        cancelInlineRename()
        guard findNodeById?(nodeId) != nil,
              let item = collectionView.item(at: indexPath) as? NodeCollectionViewItem else {
            clearInlineRenameState()
            return
        }

        inlineRenameNodeId = nodeId
        inlineRenameItem = item
        item.beginInlineRename(onCommit: { [weak self] newName in
            self?.commitInlineRename(newName)
        }, onCancel: { [weak self] in
            self?.handleInlineRenameCancelled()
        })
    }

    private func commitInlineRename(_ newName: String) {
        guard let nodeId = inlineRenameNodeId else {
            clearInlineRenameState()
            return
        }
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            handleInlineRenameCancelled()
            return
        }
        onNodeRenamed?(nodeId, trimmed)
        clearInlineRenameState()
    }

    private func handleInlineRenameCancelled() {
        suppressNextSelection = true
        clearInlineRenameState()
    }

    private func clearInlineRenameState() {
        inlineRenameItem = nil
        inlineRenameNodeId = nil
    }

    func toggleSelection(for nodeId: UUID) {
        if selectedNodeIds.contains(nodeId) {
            selectedNodeIds.remove(nodeId)
        } else {
            selectedNodeIds.insert(nodeId)
        }
        reloadVisibleSelection()
    }

    private func reloadVisibleSelection() {
        for (index, _) in visibleRows.enumerated() {
            let indexPath = IndexPath(item: index, section: 0)
            collectionView.reloadItems(at: [indexPath])
        }
    }

    // MARK: - Drop Indicator

    /// Where a dragged bookmark goes, as indices of visible rows.
    private enum DropPlace {
        case on(Int), before(Int), after(Int), end
    }

    private func gridDropPlace(for draggingInfo: NSDraggingInfo) -> DropPlace {
        let point = collectionView.convert(draggingInfo.draggingLocation, from: nil)
        guard let last = visibleRows.indices.last, let lastFrame = frameForItem(at: IndexPath(item: last, section: 0)), point.y <= lastFrame.maxY,
              let index = (collectionView.collectionViewLayout as? GridLayout)?.nearest(to: point),
              let frame = frameForItem(at: IndexPath(item: index, section: 0)) else { return .end }
        if visibleRows[index].canOpen { return point.x < frame.midX ? .before(index) : .after(index) }
        return point.y < frame.minY + frame.height * 0.25 ? .before(index) : .on(index)
    }

    private func showGridDropIndicator(at place: DropPlace) {
        func frame(_ index: Int) -> NSRect { frameForItem(at: IndexPath(item: index, section: 0)) ?? .zero }
        func sideLine(_ frame: NSRect, x: CGFloat) -> NSRect {
            NSRect(x: max(0, x - 1), y: frame.minY + 8, width: 2, height: frame.height - 16)
        }
        switch place {
        case .on(let index): dropIndicator.showHighlight(in: frame(index).insetBy(dx: 2, dy: 2))
        case .before(let index) where visibleRows[index].canOpen: dropIndicator.showLine(in: sideLine(frame(index), x: frame(index).minX - GridLayout.gap / 2))
        case .before(let index): dropIndicator.showLine(in: NSRect(x: 12, y: max(0, frame(index).minY - 2), width: collectionView.bounds.width - 24, height: 2))
        case .after(let index): dropIndicator.showLine(in: sideLine(frame(index), x: frame(index).maxX + GridLayout.gap / 2))
        case .end:
            let bottom = visibleRows.indices.last.map { frame($0).maxY } ?? 0
            dropIndicator.showLine(in: NSRect(x: 12, y: bottom + 2, width: collectionView.bounds.width - 24, height: 2))
        }
    }

    private func showDropIndicator(at indexPath: IndexPath, operation: NSCollectionView.DropOperation) {
        switch operation {
        case .on:
            guard let frame = frameForItem(at: indexPath) else {
                hideDropIndicator()
                return
            }
            dropIndicator.showHighlight(in: frame.insetBy(dx: 2, dy: 2))
        case .before:
            guard let frame = insertionLineFrame(for: indexPath) else {
                hideDropIndicator()
                return
            }
            dropIndicator.showLine(in: frame)
        default:
            hideDropIndicator()
        }
    }

    private func hideDropIndicator() {
        dropIndicator.hide()
    }

    private func frameForItem(at indexPath: IndexPath) -> NSRect? {
        collectionView.layoutAttributesForItem(at: indexPath)?.frame
    }

    private func insertionLineFrame(for indexPath: IndexPath) -> NSRect? {
        let lineHeight: CGFloat = 2
        var depth = 0
        var y: CGFloat = listMetrics.verticalGap / 2

        if indexPath.item < visibleRows.count,
           let frame = frameForItem(at: indexPath) {
            depth = visibleRows[indexPath.item].depth
            y = frame.minY - listMetrics.verticalGap / 2
        } else if let lastIndex = visibleRows.indices.last,
                  let frame = frameForItem(at: IndexPath(item: lastIndex, section: 0)) {
            depth = 0
            y = frame.maxY + listMetrics.verticalGap / 2
        }

        let x = listMetrics.leftPadding + CGFloat(depth) * listMetrics.indentWidth
        let width = max(8, collectionView.bounds.width - x - listMetrics.leftPadding)
        return NSRect(x: x, y: y - lineHeight / 2, width: width, height: lineHeight)
    }

    private func shouldDropOnItem(at indexPath: IndexPath, draggingInfo: NSDraggingInfo) -> Bool {
        let location = collectionView.convert(draggingInfo.draggingLocation, from: nil)
        guard let frame = collectionView.layoutAttributesForItem(at: indexPath)?.frame else {
            return true
        }
        let upper = frame.minY + frame.height * 0.25
        let lower = frame.maxY - frame.height * 0.25
        return location.y >= upper && location.y <= lower
    }
}

// MARK: - Emoji Helper

extension NodeListViewController {
    static func imageFromEmoji(_ emoji: String, size: CGFloat) -> NSImage {
        let image = NSImage(size: NSSize(width: size, height: size))
        image.lockFocus()
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: size * 0.85)
        ]
        let string = NSAttributedString(string: emoji, attributes: attributes)
        let stringSize = string.size()
        let x = (size - stringSize.width) / 2
        let y = (size - stringSize.height) / 2
        string.draw(at: NSPoint(x: x, y: y))
        image.unlockFocus()
        image.isTemplate = false
        return image
    }
}

// MARK: - NSCollectionViewDataSource

extension NodeListViewController: NSCollectionViewDataSource {
    func numberOfSections(in collectionView: NSCollectionView) -> Int {
        1
    }

    func collectionView(_ collectionView: NSCollectionView, numberOfItemsInSection section: Int) -> Int {
        visibleRows.count
    }

    func collectionView(_ collectionView: NSCollectionView, itemForRepresentedObjectAt indexPath: IndexPath) -> NSCollectionViewItem {
        let item = collectionView.makeItem(withIdentifier: NodeCollectionViewItem.identifier, for: indexPath)
        guard let nodeItem = item as? NodeCollectionViewItem else { return item }
        guard let row = row(at: indexPath) else { return item }
        configure(nodeItem, for: row)
        return nodeItem
    }

    private func configure(_ nodeItem: NodeCollectionViewItem, for row: NodeListRow) {
        let isSelected = selectedNodeIds.contains(row.node.id) || row.id == highlightedId
        // Rows from another workspace can be opened here, but are edited in their own workspace.
        let canEdit = row.otherWorkspaceId == nil
        let linkMetrics = shownLayout == .grid ? ListMetrics.tile : listMetrics

        switch row.node {
        case .folder(let folder):
            let isHeader = otherWorkspaceIds.contains(folder.id)
            let icon = NSImage(systemSymbolName: isHeader ? "square.stack" : row.isSharedHeader ? "square.on.square" : "folder.fill", accessibilityDescription: nil)
            icon?.isTemplate = true
            nodeItem.configure(
                title: folder.name,
                icon: icon,
                titleFont: listMetrics.folderTitleFont,
                depth: row.depth,
                metrics: listMetrics,
                showDelete: false,
                onDelete: nil,
                isSelected: isSelected,
                folder: isHeader ? nil : (folder.id, folder.children.count, folder.isExpanded || isSearchActive)
            )
        case .link(let link):
            var iconToUse: NSImage?
            var shouldFetch = true

            if let customIcon = link.customIcon {
                shouldFetch = false
                switch customIcon {
                case .emoji(let emoji):
                    iconToUse = Self.imageFromEmoji(emoji, size: 20)
                case .sfSymbol(let name):
                    let config = NSImage.SymbolConfiguration(pointSize: 14, weight: .medium)
                    let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
                        .withSymbolConfiguration(config)
                    image?.isTemplate = true
                    iconToUse = image
                case .cachedFavicon(let path):
                    if FileManager.default.fileExists(atPath: path),
                       let image = NSImage(contentsOfFile: path) {
                        image.isTemplate = false
                        iconToUse = image
                    } else {
                        let globeConfig = NSImage.SymbolConfiguration(pointSize: 14, weight: .medium)
                        let placeholder = NSImage(systemSymbolName: "globe", accessibilityDescription: nil)?.withSymbolConfiguration(globeConfig)
                        placeholder?.isTemplate = true
                        iconToUse = placeholder
                    }
                }
            } else if let path = link.faviconPath,
               FileManager.default.fileExists(atPath: path),
               let image = NSImage(contentsOfFile: path) {
                image.isTemplate = false
                iconToUse = image
                shouldFetch = false
            } else {
                let globeIconConfig = NSImage.SymbolConfiguration(pointSize: 14, weight: .medium)
                let placeholder = NSImage(systemSymbolName: "globe", accessibilityDescription: nil)?.withSymbolConfiguration(globeIconConfig)
                placeholder?.isTemplate = true
                iconToUse = placeholder
            }

            nodeItem.configure(
                title: link.title,
                icon: iconToUse,
                titleFont: linkMetrics.linkTitleFont,
                depth: row.depth,
                metrics: linkMetrics,
                showDelete: canEdit,
                onDelete: { [weak self] in
                    self?.onNodeDeleted?(link.id)
                    self?.clearSelections()
                },
                isSelected: isSelected,
                isScheduled: link.scheduledOpenAt != nil,
                scheduleBadgeBackgroundColor: Palette.surface,
                tooltipURL: link.url,
                tags: link.tags
            )

            if shouldFetch, let url = URL(string: link.url) {
                FaviconService.shared.favicon(for: url, cachedPath: link.faviconPath) { _, path in
                    guard let path else { return }
                    // Notify parent to update favicon path
                    NotificationCenter.default.post(
                        name: .init("UpdateLinkFavicon"),
                        object: nil,
                        userInfo: ["linkId": link.id, "path": path]
                    )
                }
            }
        case .note(let note):
            let iconToUse: NSImage? = {
                if let customIcon = note.customIcon {
                    switch customIcon {
                    case .emoji(let emoji):
                        return Self.imageFromEmoji(emoji, size: 20)
                    case .sfSymbol(let name):
                        let config = NSImage.SymbolConfiguration(pointSize: 14, weight: .medium)
                        let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
                            .withSymbolConfiguration(config)
                        image?.isTemplate = true
                        return image
                    case .cachedFavicon(let path):
                        if FileManager.default.fileExists(atPath: path),
                           let image = NSImage(contentsOfFile: path) {
                            image.isTemplate = false
                            return image
                        }
                        return nil
                    }
                }
                let config = NSImage.SymbolConfiguration(pointSize: 14, weight: .medium)
                let image = NSImage(systemSymbolName: "text.document.fill", accessibilityDescription: nil)?
                    .withSymbolConfiguration(config)
                image?.isTemplate = true
                return image
            }()

            nodeItem.configure(
                title: note.title,
                icon: iconToUse,
                titleFont: linkMetrics.linkTitleFont,
                depth: row.depth,
                metrics: linkMetrics,
                showDelete: canEdit,
                onDelete: { [weak self] in
                    self?.onNodeDeleted?(note.id)
                    self?.clearSelections()
                },
                isSelected: isSelected
            )
        }
    }

    func collectionView(_ collectionView: NSCollectionView,
                        willDisplay item: NSCollectionViewItem,
                        forRepresentedObjectAt indexPath: IndexPath) {
        guard let row = row(at: indexPath) else { return }
        if pendingInsertedIds.remove(row.id) != nil {
            animateInsert(item: item)
        } else {
            item.view.alphaValue = 1
        }
    }
}

// MARK: - NSCollectionViewDelegate

extension NodeListViewController: NSCollectionViewDelegate {
    func collectionView(_ collectionView: NSCollectionView, canDragItemsAt indexPaths: Set<IndexPath>, with event: NSEvent) -> Bool {
        guard !isSearchActive else {
            return false
        }

        // A selection is dragged as a whole, to the sidebar only.
        guard selectedNodeIds.isEmpty || indexPaths.allSatisfy({ row(at: $0).map { selectedNodeIds.contains($0.id) } ?? false }) else {
            return false
        }
        if indexPaths.contains(where: { row(at: $0)?.isSharedHeader == true }) { return false }

        return true
    }

    func collectionView(_ collectionView: NSCollectionView, didSelectItemsAt indexPaths: Set<IndexPath>) {
        guard let indexPath = indexPaths.first, let row = row(at: indexPath) else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if self.isDraggingItems { return }
            if self.suppressNextSelection {
                self.suppressNextSelection = false
                self.collectionView.deselectItems(at: indexPaths)
                return
            }
            if self.inlineRenameNodeId != nil {
                self.collectionView.deselectItems(at: indexPaths)
                return
            }
            if !self.collectionView.selectionIndexPaths.contains(indexPath) { return }

            // Check for Cmd key modifier for multi-selection
            if NSEvent.modifierFlags.contains(.command), row.otherWorkspaceId == nil, !row.isSharedHeader {
                self.toggleSelection(for: row.node.id)
                self.collectionView.deselectItems(at: indexPaths)
                return
            }

            // Clear selections on regular click
            if !self.selectedNodeIds.isEmpty {
                self.clearSelections()
            }

            switch row.node {
            case .folder where row.otherWorkspaceId != nil:
                self.onShowWorkspace?(row.otherWorkspaceId!)
            case .folder(let folder):
                self.onFolderToggled?(folder.id, !folder.isExpanded)
            case .link(let link):
                self.onNodeSelected?(link.id)
            case .note(let note):
                self.onNodeSelected?(note.id)
            }

            self.collectionView.deselectItems(at: indexPaths)
        }
    }

    func collectionView(_ collectionView: NSCollectionView, pasteboardWriterForItemAt indexPath: IndexPath) -> NSPasteboardWriting? {
        guard let row = row(at: indexPath) else { return nil }
        let pasteboardItem = NSPasteboardItem()
        pasteboardItem.setString(row.node.id.uuidString, forType: nodePasteboardType)
        return pasteboardItem
    }

    func collectionView(_ collectionView: NSCollectionView,
                        draggingSession session: NSDraggingSession,
                        willBeginAt screenPoint: NSPoint,
                        forItemsAt indexPaths: Set<IndexPath>) {
        isDraggingItems = true
        NodeRowView.isDragging = true
        NodeRowView.hideSharedTooltip()
    }

    func collectionView(_ collectionView: NSCollectionView,
                        draggingSession session: NSDraggingSession,
                        endedAt screenPoint: NSPoint,
                        dragOperation operation: NSDragOperation) {
        isDraggingItems = false
        NodeRowView.isDragging = false
        hideDropIndicator()
    }

    func collectionView(_ collectionView: NSCollectionView,
                        validateDrop draggingInfo: NSDraggingInfo,
                        proposedIndexPath proposedDropIndexPath: AutoreleasingUnsafeMutablePointer<NSIndexPath>,
                        dropOperation proposedDropOperation: UnsafeMutablePointer<NSCollectionView.DropOperation>) -> NSDragOperation {
        if isSearchActive || !selectedNodeIds.isEmpty {
            hideDropIndicator()
            return []
        }

        if shownLayout == .grid {
            let place = gridDropPlace(for: draggingInfo)
            let index: Int
            switch place {
            case .on(let row), .before(let row): index = row
            case .after(let row): index = row + 1
            case .end: index = visibleRows.count
            }
            proposedDropIndexPath.pointee = NSIndexPath(forItem: index, inSection: 0)
            if case .on = place { proposedDropOperation.pointee = .on } else { proposedDropOperation.pointee = .before }
            showGridDropIndicator(at: place)
            return .move
        }

        let indexPath = proposedDropIndexPath.pointee as IndexPath
        if indexPath.item < visibleRows.count,
           let row = row(at: indexPath),
           case .folder = row.node,
           shouldDropOnItem(at: indexPath, draggingInfo: draggingInfo) {
            proposedDropOperation.pointee = .on
        } else {
            proposedDropOperation.pointee = .before
        }

        showDropIndicator(at: indexPath, operation: proposedDropOperation.pointee)

        return .move
    }

    func collectionView(_ collectionView: NSCollectionView,
                        acceptDrop draggingInfo: NSDraggingInfo,
                        indexPath: IndexPath,
                        dropOperation: NSCollectionView.DropOperation) -> Bool {
        hideDropIndicator()
        guard let idString = draggingInfo.draggingPasteboard.string(forType: nodePasteboardType),
              let nodeId = UUID(uuidString: idString),
              let nodes = nodeProvider?() else { return false }

        let place: DropPlace = shownLayout == .grid ? gridDropPlace(for: draggingInfo)
            : indexPath.item >= visibleRows.count ? .end
            : dropOperation == .on ? .on(indexPath.item) : .before(indexPath.item)
        var targetParentId: UUID?
        var targetIndex = nodes.count
        let isShared: Bool
        func target(nextTo row: NodeListRow, offset: Int) {
            guard let location = findNodeLocation?(row.id) else { return }
            targetParentId = location.parentId
            targetIndex = location.index + offset
        }
        switch place {
        case .on(let index):
            isShared = visibleRows[index].isShared
            if visibleRows[index].isSharedHeader {
                targetIndex = .max
            } else if case .folder(let folder) = visibleRows[index].node {
                targetParentId = folder.id
                targetIndex = folder.children.count
            } else {
                target(nextTo: visibleRows[index], offset: 0)
            }
        case .before(let index):
            // Just above the header is still the end of the workspace.
            isShared = visibleRows[index].isShared && !visibleRows[index].isSharedHeader
            target(nextTo: visibleRows[index], offset: 0)
        case .after(let index):
            isShared = visibleRows[index].isShared
            target(nextTo: visibleRows[index], offset: 1)
        case .end:
            // Below everything means below the shared bookmarks, when they are shown.
            isShared = visibleRows.last?.isShared ?? false
            if isShared { targetIndex = .max }
        }

        if targetIndex < 0 { targetIndex = nodes.count }
        onNodeMoved?(nodeId, targetParentId, targetIndex, isShared)
        return true
    }
}

// MARK: - NSMenuDelegate

extension NodeListViewController: NSMenuDelegate {
    func menuNeedsUpdate(_ menu: NSMenu) {
        NodeRowView.hideSharedTooltip()
        menu.removeAllItems()

        // Check for bulk selection context menu
        if isBulkContextMenu && selectedNodeIds.count > 0 {
            populateBulkContextMenu(menu)
            return
        }

        guard let indexPath = contextIndexPath,
              let row = row(at: indexPath) else {
            let newFolder = NSMenuItem(title: tr("新增資料夾…", "New Folder…"), action: #selector(contextNewFolder), keyEquivalent: "")
            newFolder.target = self
            menu.addItem(newFolder)

            let newNote = NSMenuItem(title: tr("新增筆記…", "New Note…"), action: #selector(contextNewNote), keyEquivalent: "")
            newNote.target = self
            menu.addItem(newNote)
            addFolderStateItems(to: menu)
            menu.addItem(.separator())
            let layoutItem = NSMenuItem(title: tr("顯示方式", "Layout"), action: nil, keyEquivalent: "")
            let layoutMenu = NSMenu()
            BookmarkLayout.addItems(to: layoutMenu, current: bookmarkLayout) { [weak self] in self?.onLayoutChosen?($0) }
            RowDetail.addItems(to: layoutMenu) { [weak self] in self?.redrawRows() }
            layoutItem.submenu = layoutMenu
            menu.addItem(layoutItem)
            return
        }

        let node = row.node

        if let workspaceId = row.otherWorkspaceId {
            if case .link = node {
                menu.addItem(ActionMenuItem(title: tr("開啟", "Open")) { [weak self] in self?.onNodeSelected?(node.id) })
                let openIn = NSMenuItem(title: tr("這次改用其他瀏覽器開啟", "Open Once In"), action: nil, keyEquivalent: "")
                openIn.submenu = BrowserMenu.targets { [weak self] in self?.onOpenLinkIn?(node.id, $0) }
                menu.addItem(openIn)
            }
            menu.addItem(ActionMenuItem(title: tr("切換到這個工作區", "Go to This Workspace")) { [weak self] in self?.onShowWorkspace?(workspaceId) })
            return
        }

        if row.isSharedHeader {
            menu.addItem(ActionMenuItem(title: tr("管理共用書籤", "Manage Shared Bookmarks")) { [weak self] in self?.onManageShared?() })
            menu.addItem(.separator())
            menu.addItem(ActionMenuItem(title: tr("在共用中新增資料夾…", "New Folder in Shared…")) { [weak self] in self?.onNewFolderRequested?(node.id) })
            menu.addItem(ActionMenuItem(title: tr("在共用中新增筆記…", "New Note in Shared…")) { [weak self] in self?.onNewNoteRequested?(node.id) })
            return
        }

        switch node {
        case .folder(let folder):
            let newNested = NSMenuItem(title: tr("新增子資料夾…", "New Subfolder…"), action: #selector(contextNewNestedFolder(_:)), keyEquivalent: "")
            newNested.target = self
            newNested.representedObject = node.id
            menu.addItem(newNested)

            let newNoteInFolder = NSMenuItem(title: tr("在資料夾中新增筆記…", "New Note in Folder…"), action: #selector(contextNewNoteInFolder(_:)), keyEquivalent: "")
            newNoteInFolder.target = self
            newNoteInFolder.representedObject = node.id
            menu.addItem(newNoteInFolder)

            let hasLinks = folder.children.contains { if case .link = $0 { return true } else { return false } }
            let openLinks = NSMenuItem(title: tr("開啟所有連結", "Open All Links"), action: hasLinks ? #selector(contextOpenFolderLinks(_:)) : nil, keyEquivalent: "")
            openLinks.target = self
            openLinks.representedObject = node.id
            if !hasLinks {
                openLinks.isEnabled = false
            }
            menu.addItem(openLinks)

            let folderId = node.id
            menu.addItem(ActionMenuItem(title: tr("為所有連結加上標籤…", "Add Tags to All Links…")) { [weak self] in self?.onAddTags?([folderId]) })

            menu.addItem(NSMenuItem.separator())

            let rename = NSMenuItem(title: tr("重新命名…", "Rename…"), action: #selector(contextRename), keyEquivalent: "")
            rename.target = self
            menu.addItem(rename)

            addMoveItems(to: menu, isShared: row.isShared) { [weak self] in self?.onNodeMovedToWorkspace?(node.id, $0) }

            let delete = NSMenuItem(title: tr("刪除", "Delete"), action: #selector(contextDelete), keyEquivalent: "")
            delete.target = self
            delete.representedObject = node.id
            menu.addItem(delete)
        case .link:
            // Pins belong to one workspace, so shared links have none.
            if !row.isShared, currentWorkspaceIdProvider?() != Workspace.sharedId {
                let pinItem = NSMenuItem(title: tr("釘選此連結", "Pin This Link"), action: #selector(contextPinLink(_:)), keyEquivalent: "")
                pinItem.target = self
                pinItem.representedObject = node.id
                if let canPin = canPinLink, !canPin() {
                    pinItem.isEnabled = false
                    pinItem.title = tr("已達釘選上限", "No More Room for Pins")
                }
                menu.addItem(pinItem)
                menu.addItem(NSMenuItem.separator())
            }

            let rename = NSMenuItem(title: tr("重新命名…", "Rename…"), action: #selector(contextRename), keyEquivalent: "")
            rename.target = self
            menu.addItem(rename)

            let editUrl = NSMenuItem(title: tr("編輯網址…", "Edit Address…"), action: #selector(contextEditUrl(_:)), keyEquivalent: "")
            editUrl.target = self
            editUrl.representedObject = node.id
            menu.addItem(editUrl)

            let linkId = node.id
            menu.addItem(ActionMenuItem(title: tr("編輯標籤…", "Edit Tags…")) { [weak self] in self?.onEditTags?(linkId) })

            let openIn = NSMenuItem(title: tr("這次改用其他瀏覽器開啟", "Open Once In"), action: nil, keyEquivalent: "")
            openIn.submenu = BrowserMenu.targets { [weak self] target in self?.onOpenLinkIn?(linkId, target) }
            menu.addItem(openIn)

            menu.addItem(NSMenuItem.separator())

            let changeIcon = NSMenuItem(title: tr("更換圖示…", "Change Icon…"), action: #selector(contextChangeIcon(_:)), keyEquivalent: "")
            changeIcon.target = self
            changeIcon.representedObject = node.id
            menu.addItem(changeIcon)

            let scheduleItem = NSMenuItem(title: tr("排程開啟", "Schedule"), action: nil, keyEquivalent: "")
            let scheduleSubmenu = NSMenu()

            for preset in SchedulePresets.all {
                let item = NSMenuItem(title: preset.label, action: #selector(contextScheduleLink(_:)), keyEquivalent: "")
                item.target = self
                item.representedObject = ScheduleMenuPayload(linkId: node.id, component: preset.component, value: preset.value)
                scheduleSubmenu.addItem(item)
            }
            if case .link(let link) = node, link.scheduledOpenAt != nil {
                scheduleSubmenu.addItem(.separator())
                let clear = NSMenuItem(title: tr("清除排程", "Clear Schedule"), action: #selector(contextClearSchedule(_:)), keyEquivalent: "")
                clear.target = self
                clear.representedObject = node.id
                scheduleSubmenu.addItem(clear)
            }
            scheduleItem.submenu = scheduleSubmenu
            menu.addItem(scheduleItem)

            addMoveItems(to: menu, isShared: row.isShared) { [weak self] in self?.onNodeMovedToWorkspace?(node.id, $0) }

            let delete = NSMenuItem(title: tr("刪除", "Delete"), action: #selector(contextDelete), keyEquivalent: "")
            delete.target = self
            delete.representedObject = node.id
            menu.addItem(delete)
        case .note:
            let rename = NSMenuItem(title: tr("重新命名…", "Rename…"), action: #selector(contextRename), keyEquivalent: "")
            rename.target = self
            menu.addItem(rename)

            menu.addItem(NSMenuItem.separator())

            let changeIcon = NSMenuItem(title: tr("更換圖示…", "Change Icon…"), action: #selector(contextChangeIcon(_:)), keyEquivalent: "")
            changeIcon.target = self
            changeIcon.representedObject = node.id
            menu.addItem(changeIcon)

            addMoveItems(to: menu, isShared: row.isShared) { [weak self] in self?.onNodeMovedToWorkspace?(node.id, $0) }

            let delete = NSMenuItem(title: tr("刪除", "Delete"), action: #selector(contextDelete), keyEquivalent: "")
            delete.target = self
            delete.representedObject = node.id
            menu.addItem(delete)
        }
    }

    @objc private func contextNewFolder() {
        onNewFolderRequested?(nil)
    }

    @objc private func contextNewNote() {
        onNewNoteRequested?(nil)
    }

    @objc private func contextNewNestedFolder(_ sender: NSMenuItem) {
        guard let nodeId = sender.representedObject as? UUID else { return }
        onNewFolderRequested?(nodeId)
    }

    @objc private func contextNewNoteInFolder(_ sender: NSMenuItem) {
        guard let nodeId = sender.representedObject as? UUID else { return }
        onNewNoteRequested?(nodeId)
    }

    @objc private func contextRename() {
        guard let indexPath = contextIndexPath,
              let row = row(at: indexPath) else { return }
        beginInlineRename(nodeId: row.id, indexPath: indexPath)
    }

    @objc private func contextEditUrl(_ sender: NSMenuItem) {
        guard let nodeId = sender.representedObject as? UUID,
              let node = findNodeById?(nodeId),
              case .link(let link) = node else { return }
        onEditUrlRequested?(link)
    }

    @objc private func contextDelete(_ sender: NSMenuItem) {
        guard let nodeId = sender.representedObject as? UUID else { return }
        onNodeDeleted?(nodeId)
    }

    private func addFolderStateItems(to menu: NSMenu) {
        guard visibleRows.contains(where: { if case .folder = $0.node { return true }; return false }) else { return }
        menu.addItem(.separator())
        menu.addItem(ActionMenuItem(title: tr("全部收合", "Collapse All")) { [weak self] in self?.onAllFoldersExpanded?(false) })
        menu.addItem(ActionMenuItem(title: tr("全部展開", "Expand All")) { [weak self] in self?.onAllFoldersExpanded?(true) })
    }

    /// What dragging a row moves: the whole selection if the row is part of one.
    func draggedNodeIds(from id: UUID) -> [UUID] {
        selectedNodeIds.contains(id) ? visibleRows.map(\.id).filter(selectedNodeIds.contains) : [id]
    }

    /// Adds "移到共用" and a menu of workspaces. Shared items can go to any workspace, also the current one.
    private func addMoveItems(to menu: NSMenu, isShared: Bool, move: @escaping (UUID) -> Void) {
        let currentId = currentWorkspaceIdProvider?()
        let isShared = isShared || currentId == Workspace.sharedId
        if !isShared {
            menu.addItem(ActionMenuItem(title: tr("移到共用", "Move to Shared")) { move(Workspace.sharedId) })
        }
        let submenu = NSMenu()
        for workspace in workspacesProvider?() ?? [] where isShared || workspace.id != currentId {
            submenu.addItem(ActionMenuItem(title: workspace.name) { move(workspace.id) })
        }
        let item = NSMenuItem(title: tr("移到", "Move to"), action: nil, keyEquivalent: "")
        item.submenu = submenu
        menu.addItem(item)
    }

    @objc private func contextOpenFolderLinks(_ sender: NSMenuItem) {
        guard let nodeId = sender.representedObject as? UUID else { return }
        onOpenFolderLinks?(nodeId)
    }

    @objc private func contextPinLink(_ sender: NSMenuItem) {
        guard let nodeId = sender.representedObject as? UUID else { return }
        onPinLink?(nodeId)
    }

    @objc private func contextChangeIcon(_ sender: NSMenuItem) {
        guard let nodeId = sender.representedObject as? UUID,
              let indexPath = contextIndexPath,
              let item = collectionView.item(at: indexPath) else { return }
        onChangeIconRequested?(nodeId, item.view)
    }

    @objc private func contextScheduleLink(_ sender: NSMenuItem) {
        guard let payload = sender.representedObject as? ScheduleMenuPayload else { return }
        guard let fireDate = Calendar.current.date(byAdding: payload.component, value: payload.value, to: Date()) else { return }
        onLinkScheduled?(payload.linkId, fireDate)
    }

    @objc private func contextClearSchedule(_ sender: NSMenuItem) {
        guard let linkId = sender.representedObject as? UUID else { return }
        onLinkScheduleCleared?(linkId)
    }

    private func populateBulkContextMenu(_ menu: NSMenu) {
        let count = selectedNodeIds.count

        // Resolve selected nodes
        let nodes = selectedNodeIds.compactMap { id in
            findNodeById?(id)
        }

        // 1. Move to another workspace or the shared bookmarks
        let selectedRows = visibleRows.filter { selectedNodeIds.contains($0.id) }
        addMoveItems(to: menu, isShared: !selectedRows.isEmpty && selectedRows.allSatisfy(\.isShared)) { [weak self] workspaceId in
            guard let self else { return }
            self.onBulkNodesMovedToWorkspace?(Array(self.selectedNodeIds), workspaceId)
            self.clearSelections()
        }

        // 2. Group in New Folder
        let groupItem = NSMenuItem(title: tr("放進新資料夾", "Put in New Folder"), action: #selector(bulkGroupInFolder), keyEquivalent: "")
        groupItem.target = self
        menu.addItem(groupItem)

        let taggedIds = Array(selectedNodeIds)
        menu.addItem(ActionMenuItem(title: tr("加上標籤…", "Add Tags…")) { [weak self] in self?.onAddTags?(taggedIds) })

        // 3. Open Links (selected links + root-level links from selected folders)
        var openableLinkCount = 0
        for node in nodes {
            switch node {
            case .link:
                openableLinkCount += 1
            case .note:
                break
            case .folder(let folder):
                openableLinkCount += folder.children.filter { if case .link = $0 { return true } else { return false } }.count
            }
        }

        if openableLinkCount > 0 {
            let openItem = NSMenuItem(title: tr("開啟 \(openableLinkCount) 個連結", "Open " + plural(openableLinkCount, "Link")), action: #selector(bulkOpenLinks), keyEquivalent: "")
            openItem.target = self
            menu.addItem(openItem)
        }

        // 4. Copy Links (only if there are direct links)
        let linkCount = nodes.filter { node in
            if case .link = node { return true }
            return false
        }.count

        if linkCount > 0 {
            let copyItem = NSMenuItem(title: tr("複製 \(linkCount) 個連結", "Copy " + plural(linkCount, "Link")), action: #selector(bulkCopyLinks), keyEquivalent: "")
            copyItem.target = self
            menu.addItem(copyItem)
        }

        menu.addItem(NSMenuItem.separator())

        // 5. Delete All
        let deleteItem = NSMenuItem(title: tr("刪除 \(count) 個項目…", "Delete " + plural(count, "Item") + "…"), action: #selector(bulkDelete), keyEquivalent: "")
        deleteItem.target = self
        menu.addItem(deleteItem)
    }

    @objc private func bulkGroupInFolder() {
        let nodeIds = Array(selectedNodeIds)
        guard !nodeIds.isEmpty else { return }

        if let folderId = onBulkNodesGrouped?(nodeIds, tr("未命名", "Untitled")) {
            DispatchQueue.main.async { [weak self] in
                self?.clearSelections()
            }
            scheduleInlineRename(for: folderId)
        }
    }

    @objc private func bulkCopyLinks() {
        onBulkNodesCopied?(Array(selectedNodeIds))
        clearSelections()
    }

    @objc private func bulkOpenLinks() {
        onBulkOpenLinks?(Array(selectedNodeIds))
        clearSelections()
    }

    @objc private func bulkDelete() {
        let count = selectedNodeIds.count
        guard count > 0 else { return }

        let alert = NSAlert()
        alert.messageText = tr("刪除 \(count) 個項目", "Delete " + plural(count, "Item"))
        alert.informativeText = tr("可以按 ⌘Z 還原。", "You can undo this with ⌘Z.")
        alert.addButton(withTitle: tr("刪除", "Delete"))
        alert.addButton(withTitle: tr("取消", "Cancel"))
        alert.alertStyle = .warning

        if alert.runModal() == .alertFirstButtonReturn {
            onBulkNodesDeleted?(Array(selectedNodeIds))
            clearSelections()
        }
    }
}

// MARK: - Supporting Types

/// The shared bookmarks as listed in a workspace.
struct SharedSection {
    let nodes: [Node]
    let isExpanded: Bool
}

private struct NodeListRow {
    let node: Node
    let depth: Int
    /// Set for search results from a workspace that is not the current one.
    var otherWorkspaceId: UUID?
    /// Part of the shared section, including its header.
    var isShared = false

    var isSharedHeader: Bool { id == Workspace.sharedId }

    var id: UUID {
        node.id
    }

    var canOpen: Bool {
        if case .folder = node { return false }
        return true
    }
}



private final class ContextMenuCollectionView: NSCollectionView {
    var onContextRequest: ((IndexPath?) -> Void)?
    var onDragExit: (() -> Void)?
    var onBackgroundClick: (() -> Void)?
    weak var parentViewController: NodeListViewController?

    override var mouseDownCanMoveWindow: Bool {
        false
    }

    override func mouseDown(with event: NSEvent) {
        let location = convert(event.locationInWindow, from: nil)
        let indexPath = indexPathForItem(at: location)

        // If clicking on empty space, notify the callback
        if indexPath == nil {
            onBackgroundClick?()
        }

        // Always call super to allow normal click handling
        super.mouseDown(with: event)
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let location = convert(event.locationInWindow, from: nil)
        let indexPath = indexPathForItem(at: location)

        // Check if clicked item is in selection for bulk context menu
        if let parentVC = parentViewController {
            if let indexPath = indexPath,
               let row = parentVC.row(at: indexPath),
               parentVC.selectedNodeIds.contains(row.node.id),
               parentVC.selectedNodeIds.count > 0 {
                parentVC.isBulkContextMenu = true
            } else {
                parentVC.isBulkContextMenu = false
            }
        }

        onContextRequest?(indexPath)
        return menu
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        super.draggingExited(sender)
        onDragExit?()
    }
}
