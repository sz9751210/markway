import Foundation
import os

final class AppModel {
    private let store: DataStore
    let noteStorage: NoteStorage
    private(set) var state: AppState
    var onChange: (() -> Void)?
    private let logger = Logger(subsystem: "com.arcmark.app", category: "model")

    init(store: DataStore = DataStore()) {
        self.store = store
        self.noteStorage = NoteStorage(store: store)
        self.state = store.load()

        if !state.isSettingsSelected {
            if let savedId = UserDefaults.standard.string(forKey: UserDefaultsKeys.lastSelectedWorkspaceId),
               let uuid = UUID(uuidString: savedId),
               container(uuid) != nil {
                state.selectedWorkspaceId = uuid
            }
            if state.selectedWorkspaceId == nil {
                state.selectedWorkspaceId = state.workspaces.first?.id
            }
        }
    }

    var workspaces: [Workspace] {
        state.workspaces
    }

    /// Everything that holds bookmarks: the workspaces, then the shared bookmarks if there are any.
    var workspacesAndShared: [Workspace] { state.workspacesAndShared }

    /// The workspace whose browser opens a bookmark: the one it is in, or the current one for a shared bookmark.
    func openingWorkspace(forNodeId id: UUID) -> Workspace {
        let owner = workspaceIdContaining(nodeId: id)
        return state.workspaces.first { $0.id == owner } ?? activeWorkspace
    }

    /// The current workspace, or the one shown last while Settings is open.
    var activeWorkspace: Workspace {
        guard state.isSettingsSelected else { return currentWorkspace }
        let last = UserDefaults.standard.string(forKey: UserDefaultsKeys.lastSelectedWorkspaceId).flatMap(UUID.init)
        return selectableWorkspaces.first { $0.id == last } ?? currentWorkspace
    }

    private func container(_ id: UUID) -> Workspace? {
        id == Workspace.sharedId ? state.shared : state.workspaces.first { $0.id == id }
    }

    /// Where to add something under `parentId`, which can also be the shared bookmarks themselves.
    private func destination(forParent parentId: UUID?) -> (workspaceId: UUID, parentId: UUID?) {
        guard let parentId else { return (currentWorkspace.id, nil) }
        if parentId == Workspace.sharedId { return (parentId, nil) }
        return (workspaceIdContaining(nodeId: parentId) ?? currentWorkspace.id, parentId)
    }

    /// What can be selected: the workspaces, then the page that manages the shared bookmarks.
    var selectableWorkspaces: [Workspace] { state.workspaces + [state.shared] }

    var isSharedSelected: Bool { state.selectedWorkspaceId == Workspace.sharedId }

    /// The selected workspace, or the shared bookmarks while their page is shown.
    var currentWorkspace: Workspace {
        if isSharedSelected { return state.shared }
        if let selected = state.selectedWorkspaceId,
           let workspace = state.workspaces.first(where: { $0.id == selected }) {
            return workspace
        }
        if let first = state.workspaces.first {
            return first
        }
        let fallback = Workspace(id: UUID(), name: tr("收件匣", "Inbox"), colorId: .defaultColor(), items: [], pinnedLinks: [])
        state.workspaces = [fallback]
        state.selectedWorkspaceId = fallback.id
        persist()
        return fallback
    }

    func selectWorkspace(id: UUID) {
        guard container(id) != nil else { return }
        state.selectedWorkspaceId = id
        state.isSettingsSelected = false
        UserDefaults.standard.set(id.uuidString, forKey: UserDefaultsKeys.lastSelectedWorkspaceId)
        persist()
    }

    func selectSettings() {
        state.isSettingsSelected = true
        state.selectedWorkspaceId = nil
        persist()
    }

    @discardableResult
    func createWorkspace(name: String, colorId: WorkspaceColorId) -> UUID {
        let change = beginChange(tr("新增工作區", "New Workspace")); defer { endChange(change) }
        let workspace = Workspace(id: UUID(), name: name, colorId: colorId, items: [])
        state.workspaces.append(workspace)
        state.selectedWorkspaceId = workspace.id
        UserDefaults.standard.set(workspace.id.uuidString, forKey: UserDefaultsKeys.lastSelectedWorkspaceId)
        persist()
        return workspace.id
    }

    func renameWorkspace(id: UUID, newName: String) {
        let change = beginChange(tr("重新命名工作區", "Rename Workspace")); defer { endChange(change) }
        updateWorkspace(id: id) { workspace in
            workspace.name = newName
        }
    }

    func updateWorkspaceColor(id: UUID, colorId: WorkspaceColorId) {
        let change = beginChange(tr("變更顏色", "Change Color")); defer { endChange(change) }
        updateWorkspace(id: id) { workspace in
            workspace.colorId = colorId
        }
    }

    func updateWorkspaceBrowserProfile(id: UUID, bundleId: String, profile: String?) {
        let trimmed = profile?.trimmingCharacters(in: .whitespacesAndNewlines)
        let value = (trimmed?.isEmpty ?? true) ? nil : trimmed
        updateWorkspace(id: id) { workspace in
            if let value {
                workspace.browserProfiles[bundleId] = value
            } else {
                workspace.browserProfiles.removeValue(forKey: bundleId)
            }
        }
    }

    /// Sets which browser and profile open this workspace's links. A `nil` browser follows the app default.
    func setWorkspaceBrowser(id: UUID, bundleId: String?, profile: String?) {
        let change = beginChange(tr("變更瀏覽器", "Change Browser")); defer { endChange(change) }
        updateWorkspace(id: id) { workspace in
            workspace.browserBundleId = bundleId
            if let bundleId {
                workspace.browserProfiles[bundleId] = profile
            } else {
                workspace.browserProfiles = [:]
            }
        }
    }

    /// Only changes how things look, so it is not a step to undo.
    func setLayout(id: UUID, _ layout: BookmarkLayout) {
        updateWorkspace(id: id) { $0.layout = layout == .list ? nil : layout }
    }

    /// Creates and selects a workspace that already has its bookmarks, saving once.
    @discardableResult
    func createWorkspace(name: String, colorId: WorkspaceColorId, items: [Node], browserBundleId: String?, profile: String?) -> UUID {
        let change = beginChange(tr("匯入", "Import")); defer { endChange(change) }
        var workspace = Workspace(id: UUID(), name: name, colorId: colorId, items: items, browserBundleId: browserBundleId)
        if let browserBundleId { workspace.browserProfiles[browserBundleId] = profile }
        state.workspaces.append(workspace)
        state.selectedWorkspaceId = workspace.id
        UserDefaults.standard.set(workspace.id.uuidString, forKey: UserDefaultsKeys.lastSelectedWorkspaceId)
        persist()
        return workspace.id
    }

    /// Adds an example workspace shown as a grid, and selects it.
    @discardableResult
    func addWorkspace(from template: WorkspaceTemplate) -> UUID {
        let change = beginChange(tr("新增範例工作區", "New Example Workspace")); defer { endChange(change) }
        var workspace = Workspace(id: UUID(), name: template.title, colorId: template.colorId, items: template.items)
        workspace.layout = .grid
        state.workspaces.append(workspace)
        state.selectedWorkspaceId = workspace.id
        UserDefaults.standard.set(workspace.id.uuidString, forKey: UserDefaultsKeys.lastSelectedWorkspaceId)
        persist()
        return workspace.id
    }

    /// Imports a browser profile into a new workspace that opens links in that same profile.
    /// Returns the number of links; nothing is created when there are none.
    func importBookmarks(from directory: URL, title: String, target: BrowserTarget) throws -> Int {
        let nodes = try BrowserBookmarkImporter.load(profileDirectory: directory)
        let count = Tags.links(in: nodes).count
        if count > 0 {
            createWorkspace(name: title, colorId: .ember, items: nodes,
                            browserBundleId: target.bundleId, profile: target.profile)
        }
        return count
    }

    /// Fills an untouched installation with sample bookmarks. Does nothing once anything has been added.
    func addSamplesIfUntouched() {
        guard !store.didFailToLoad, state.workspaces.count == 1, let only = state.workspaces.first,
              ["收件匣", "Inbox"].contains(only.name), only.items.isEmpty, only.pinnedLinks.isEmpty,
              only.browserBundleId == nil else { return }
        state.workspaces = SampleBookmarks.workspaces()
        selectWorkspace(id: state.workspaces[0].id)
    }

    // MARK: - Tags

    func setLinkTags(id: UUID, tags: [String]) {
        let change = beginChange(tr("編輯標籤", "Edit Tags")); defer { endChange(change) }
        updateNode(id: id) { node in
            guard case .link(var link) = node else { return }
            link.tags = Tags.normalize(tags)
            node = .link(link)
        }
    }

    func editLink(id: UUID, _ entry: EditDialog.Entry) {
        let change = beginChange(tr("編輯書籤", "Edit Bookmark")); defer { endChange(change) }
        updateNode(id: id) { node in
            guard case .link(var link) = node else { return }
            if link.url != entry.url { link.faviconPath = nil }
            link.title = entry.title
            link.url = entry.url
            link.details = entry.details
            link.tags = Tags.normalize(entry.tags)
            node = .link(link)
        }
    }

    /// Adds tags to links; folders pass them on to every link inside.
    func addTags(_ tags: [String], toNodeIds ids: [UUID]) {
        let change = beginChange(tr("加上標籤", "Add Tags")); defer { endChange(change) }
        let tags = Tags.normalize(tags)
        guard !tags.isEmpty, !ids.isEmpty else { return }
        for owner in Set(ids.compactMap(workspaceIdContaining)) {
            updateWorkspace(id: owner) { workspace in
                workspace.items = Tags.adding(tags, to: Set(ids), in: workspace.items)
            }
        }
    }

    /// Every tag in use across workspaces, for autocompletion.
    var allTags: [String] {
        Tags.counts(in: workspacesAndShared.flatMap(\.items)).map(\.tag)
    }

    func deleteWorkspace(id: UUID) {
        let change = beginChange(tr("刪除工作區", "Delete Workspace")); defer { endChange(change) }
        guard state.workspaces.count > 1 else { return }
        state.workspaces.removeAll { $0.id == id }
        dropUnusedCollapsedGroups()
        if state.selectedWorkspaceId == id {
            state.selectedWorkspaceId = state.workspaces.first?.id
            if let newId = state.selectedWorkspaceId {
                UserDefaults.standard.set(newId.uuidString, forKey: UserDefaultsKeys.lastSelectedWorkspaceId)
            }
        }
        persist()
    }

    func canMoveWorkspace(id: UUID, direction: WorkspaceMoveDirection) -> Bool {
        WorkspaceGroups.moving(id, by: direction == .left ? -1 : 1, in: state.workspaces) != nil
    }

    func moveWorkspace(id: UUID, direction: WorkspaceMoveDirection) {
        let change = beginChange(tr("移動工作區", "Move Workspace")); defer { endChange(change) }
        guard let moved = WorkspaceGroups.moving(id, by: direction == .left ? -1 : 1, in: state.workspaces) else { return }
        state.workspaces = moved
        persist()
    }

    // MARK: - Workspace groups

    /// Puts a workspace at the end of a group, creating the group if needed. `nil` takes it out of its group.
    func setWorkspaceGroup(id: UUID, group: String?) {
        let change = beginChange(tr("變更群組", "Change Group")); defer { endChange(change) }
        guard let index = state.workspaces.firstIndex(where: { $0.id == id }), state.workspaces[index].group != group else { return }
        var workspace = state.workspaces.remove(at: index)
        // Joining goes after the group's last member; leaving goes after the old group's last member.
        let neighbours = group ?? workspace.group
        let last = state.workspaces.lastIndex { $0.group == neighbours }
        workspace.group = group
        state.workspaces.insert(workspace, at: last.map { $0 + 1 } ?? index)
        if let group { state.collapsedGroups.remove(group) }
        dropUnusedCollapsedGroups()
        persist()
    }

    /// Moves a workspace into `group` (`nil` is the top level), in front of `before` or at the end.
    func placeWorkspace(id: UUID, group: String?, before: UUID?) {
        let change = beginChange(tr("移動工作區", "Move Workspace")); defer { endChange(change) }
        guard let current = state.workspaces.firstIndex(where: { $0.id == id }) else { return }
        let old = state.workspaces
        let target: Int
        if let before {
            guard let index = old.firstIndex(where: { $0.id == before }) else { return }
            target = index
        } else {
            target = group.flatMap { group in old.lastIndex { $0.group == group }.map { $0 + 1 } } ?? old.count
        }
        var workspace = state.workspaces.remove(at: current)
        workspace.group = group
        state.workspaces.insert(workspace, at: current < target ? target - 1 : target)
        state.workspaces = WorkspaceGroups.gathered(state.workspaces)
        guard state.workspaces != old else { return }
        if let group, old[current].group != group { state.collapsedGroups.remove(group) }
        dropUnusedCollapsedGroups()
        persist()
    }

    /// Moves a whole group in front of the block starting with `before`, or to the end.
    func placeGroup(_ name: String, before: UUID?) {
        let change = beginChange(tr("移動群組", "Move Group")); defer { endChange(change) }
        let members = state.workspaces.filter { $0.group == name }
        guard !members.isEmpty, !members.contains(where: { $0.id == before }) else { return }
        var rest = state.workspaces.filter { $0.group != name }
        rest.insert(contentsOf: members, at: rest.firstIndex { $0.id == before } ?? rest.count)
        let placed = WorkspaceGroups.gathered(rest)
        guard placed != state.workspaces else { return }
        state.workspaces = placed
        persist()
    }

    /// Renaming to an existing name merges the two groups.
    func renameGroup(_ name: String, to newName: String) {
        let change = beginChange(tr("重新命名群組", "Rename Group")); defer { endChange(change) }
        guard name != newName else { return }
        for index in state.workspaces.indices where state.workspaces[index].group == name {
            state.workspaces[index].group = newName
        }
        if state.collapsedGroups.remove(name) != nil { state.collapsedGroups.insert(newName) }
        state.workspaces = WorkspaceGroups.gathered(state.workspaces)
        persist()
    }

    /// Removes the group and keeps its workspaces.
    func dissolveGroup(_ name: String) {
        let change = beginChange(tr("解散群組", "Ungroup")); defer { endChange(change) }
        for index in state.workspaces.indices where state.workspaces[index].group == name {
            state.workspaces[index].group = nil
        }
        dropUnusedCollapsedGroups()
        persist()
    }

    func toggleGroup(_ name: String) {
        if state.collapsedGroups.remove(name) == nil { state.collapsedGroups.insert(name) }
        persist()
    }

    func canMoveGroup(_ name: String, by offset: Int) -> Bool {
        WorkspaceGroups.movingGroup(name, by: offset, in: state.workspaces) != nil
    }

    func moveGroup(_ name: String, by offset: Int) {
        let change = beginChange(tr("移動群組", "Move Group")); defer { endChange(change) }
        guard let moved = WorkspaceGroups.movingGroup(name, by: offset, in: state.workspaces) else { return }
        state.workspaces = moved
        persist()
    }

    private func dropUnusedCollapsedGroups() {
        state.collapsedGroups.formIntersection(WorkspaceGroups.names(state.workspaces))
    }

    // MARK: - Backup

    func makeBackup() -> Backup {
        func noteIds(_ nodes: [Node]) -> [UUID] {
            nodes.flatMap { node -> [UUID] in
                switch node {
                case .note(let note): return [note.id]
                case .folder(let folder): return noteIds(folder.children)
                case .link: return []
                }
            }
        }
        let ids = workspacesAndShared.flatMap { noteIds($0.items) }
        let notes = ids.map { ($0.uuidString, noteStorage.read(id: $0)) }
        return Backup(state: state, notes: Dictionary(notes, uniquingKeysWith: { first, _ in first }))
    }

    /// Replaces everything with the backup, after saving the current data next to the automatic backups.
    func restore(_ backup: Backup) throws {
        try store.saveBeforeRestore(makeBackup().encoded())
        onRestore?()
        for (id, content) in backup.notes {
            guard let id = UUID(uuidString: id) else { continue }
            try noteStorage.write(id: id, content: content)
        }
        let staysInSettings = state.isSettingsSelected
        state = backup.state
        state.workspaces = WorkspaceGroups.gathered(state.workspaces)
        history = UndoHistory()
        state.isSettingsSelected = staysInSettings
        let selected = selectableWorkspaces.first { $0.id == state.selectedWorkspaceId } ?? state.workspaces.first
        state.selectedWorkspaceId = staysInSettings ? nil : selected?.id
        UserDefaults.standard.set(selected?.id.uuidString, forKey: UserDefaultsKeys.lastSelectedWorkspaceId)
        persist()
    }

    // MARK: - Sync

    /// Called before a backup replaces everything, which must not reach the other Macs as deletions.
    var onRestore: (() -> Void)?

    /// Called after every change to the bookmarks or the notes is saved.
    var onSave: (() -> Void)? {
        didSet { noteStorage.onWrite = onSave }
    }

    /// Grows with every change to the bookmarks or the notes.
    var changeCount: Int { saveCount + noteStorage.writeCount }

    /// False when data.json could not be read, so an empty list must not be taken for deletions.
    var isDataLoaded: Bool { !store.didFailToLoad }

    var syncMemoryURL: URL { store.syncMemoryURL() }

    func backUpBeforeSync() throws {
        try store.saveBeforeSync(makeBackup().encoded())
    }

    /// Shows the result of a sync. Saves a backup first if anything here is deleted or replaced.
    /// `ids` maps old ids to new ones.
    func applySync(_ new: AppState, notes: [UUID: String], ids: [UUID: UUID]) throws {
        let oldList = SyncDocument.entries(of: state, excluding: [], noteText: { _ in "" })
        let nextList = SyncDocument.entries(of: new, excluding: [], noteText: { _ in "" })
        let changedNotes = notes.filter { noteStorage.read(id: $0.key) != $0.value }
        // Nothing to show, so what can be undone stays too.
        if oldList == nextList, changedNotes.isEmpty { return }
        let old = Dictionary(oldList.map { ($0.id, $0.values) }, uniquingKeysWith: { first, _ in first })
        let next = Dictionary(nextList.map { ($0.id, $0.values) }, uniquingKeysWith: { first, _ in first })
        if old.contains(where: { next[$0.key] != $0.value }) || changedNotes.contains(where: { old[$0.key.uuidString] != nil }) {
            try backUpBeforeSync()
        }
        for (id, text) in changedNotes { try noteStorage.write(id: id, content: text) }
        for (id, values) in old where next[id] == nil && values[SyncDocument.Key.kind] == SyncDocument.Kind.note.rawValue {
            UUID(uuidString: id).map(noteStorage.delete)
        }

        let staysInSettings = state.isSettingsSelected
        let selected = state.selectedWorkspaceId.map { ids[$0] ?? $0 }
        let last = UserDefaults.standard.string(forKey: UserDefaultsKeys.lastSelectedWorkspaceId).flatMap(UUID.init)
        state = new
        state.isSettingsSelected = staysInSettings
        let shown = selectableWorkspaces.first { $0.id == selected } ?? state.workspaces.first
        state.selectedWorkspaceId = staysInSettings ? nil : shown?.id
        if let last, let moved = ids[last] { UserDefaults.standard.set(moved.uuidString, forKey: UserDefaultsKeys.lastSelectedWorkspaceId) }
        // Going back to a state from before would delete what came from the other Macs.
        history = UndoHistory()
        persist()
        if store.didFailToSave { throw CocoaError(.fileWriteUnknown) }
    }

    func reorderWorkspace(id: UUID, toIndex: Int) {
        let change = beginChange(tr("移動工作區", "Move Workspace")); defer { endChange(change) }
        guard let currentIndex = state.workspaces.firstIndex(where: { $0.id == id }) else { return }
        guard toIndex >= 0 && toIndex < state.workspaces.count else { return }
        guard currentIndex != toIndex else { return }

        let workspace = state.workspaces.remove(at: currentIndex)
        state.workspaces.insert(workspace, at: toIndex)
        state.workspaces = WorkspaceGroups.gathered(state.workspaces)
        persist()
    }

    @discardableResult
    func addFolder(name: String, parentId: UUID?, isExpanded: Bool = true) -> UUID {
        let target = destination(forParent: parentId)
        guard let id = addFolder(name: name, workspaceId: target.workspaceId, parentId: target.parentId, isExpanded: isExpanded) else {
            preconditionFailure("currentWorkspace is missing from state.workspaces")
        }
        return id
    }

    @discardableResult
    func addFolder(name: String, workspaceId: UUID, parentId: UUID?, isExpanded: Bool = true) -> UUID? {
        let change = beginChange(tr("新增資料夾", "New Folder")); defer { endChange(change) }
        guard container(workspaceId) != nil else { return nil }
        let folder = Folder(id: UUID(), name: name, children: [], isExpanded: isExpanded)
        updateWorkspace(id: workspaceId) { workspace in
            insertNode(.folder(folder), parentId: parentId, index: nil, nodes: &workspace.items)
        }
        return folder.id
    }

    @discardableResult
    func addLink(urlString: String, title: String, parentId: UUID?) -> UUID {
        let target = destination(forParent: parentId)
        guard let id = addLink(urlString: urlString, title: title, workspaceId: target.workspaceId, parentId: target.parentId) else {
            preconditionFailure("currentWorkspace is missing from state.workspaces")
        }
        return id
    }

    @discardableResult
    func addLink(urlString: String, title: String, workspaceId: UUID, parentId: UUID?, tags: [String] = []) -> UUID? {
        guard container(workspaceId) != nil else { return nil }
        let change = beginChange(tr("加入書籤", "Add Bookmark")); defer { endChange(change) }
        let link = Link(id: UUID(), title: title, url: urlString, tags: Tags.normalize(tags))
        updateWorkspace(id: workspaceId) { workspace in
            insertNode(.link(link), parentId: parentId, index: nil, nodes: &workspace.items)
        }
        logger.debug("Added link \(title, privacy: .public) -> \(urlString, privacy: .public)")
        return link.id
    }

    @discardableResult
    func addNote(title: String, parentId: UUID?, content: String = "") -> UUID {
        let target = destination(forParent: parentId)
        guard let id = addNote(title: title, workspaceId: target.workspaceId, parentId: target.parentId, content: content) else {
            preconditionFailure("currentWorkspace is missing from state.workspaces")
        }
        return id
    }

    @discardableResult
    func addNote(title: String, workspaceId: UUID, parentId: UUID?, content: String = "") -> UUID? {
        let change = beginChange(tr("新增筆記", "New Note")); defer { endChange(change) }
        guard container(workspaceId) != nil else { return nil }
        let note = Note(id: UUID(), title: title, customIcon: nil)
        try? noteStorage.write(id: note.id, content: content)
        updateWorkspace(id: workspaceId) { workspace in
            insertNode(.note(note), parentId: parentId, index: nil, nodes: &workspace.items)
        }
        return note.id
    }

    func renameNode(id: UUID, newName: String) {
        let change = beginChange(tr("重新命名", "Rename")); defer { endChange(change) }
        updateNode(id: id) { node in
            switch node {
            case .folder(var folder):
                folder.name = newName
                node = .folder(folder)
            case .link(var link):
                link.title = newName
                node = .link(link)
            case .note(var note):
                note.title = newName
                node = .note(note)
            }
        }
    }

    func deleteNode(id: UUID) {
        deleteNodes(ids: [id])
    }

    func deleteNodes(ids: [UUID]) {
        let change = beginChange(tr("刪除", "Delete")); defer { endChange(change) }
        let removed = takeNodes(ids)
        guard !removed.isEmpty else { return }
        removed.forEach(deleteNoteFiles)
        persist()
    }

    /// Favicons stay: they are cached per host and shared by every link to that host.
    private func deleteNoteFiles(in node: Node) {
        switch node {
        case .note(let note):
            openChange?.deletedNotes[note.id] = noteStorage.read(id: note.id)
            noteStorage.delete(id: note.id)
        case .link:
            break
        case .folder(let folder):
            folder.children.forEach(deleteNoteFiles)
        }
    }

    // MARK: - Undo

    private var history = UndoHistory()
    /// The change being made. Changes made as part of it do not count on their own.
    private var openChange: UndoStep?
    private var saveCount = 0

    var undoName: String? { history.undoSteps.last?.name }
    var redoName: String? { history.redoSteps.last?.name }

    /// Makes everything done in `body` one step to undo.
    func asOneChange(_ name: String, _ body: () -> Void) {
        let change = beginChange(name); defer { endChange(change) }
        body()
    }

    /// Returns the number of saves so far, or `nil` inside another change.
    private func beginChange(_ name: String) -> Int? {
        guard openChange == nil else { return nil }
        openChange = UndoStep(name: name, state: state)
        return saveCount
    }

    private func endChange(_ savesBefore: Int?) {
        guard let savesBefore, let change = openChange else { return }
        openChange = nil
        if saveCount != savesBefore { history.add(change) }
    }

    /// The shared section is the only one the app names itself.
    func languageChanged() {
        state.shared.name = Workspace.emptyShared.name
    }

    func undo() {
        guard let step = history.undo(current: state) else { return }
        for (id, content) in step.deletedNotes { try? noteStorage.write(id: id, content: content) }
        go(to: step.state)
    }

    func redo() {
        guard let step = history.redo(current: state) else { return }
        step.deletedNotes.keys.forEach(noteStorage.delete)
        go(to: step.state)
    }

    private func go(to past: AppState) {
        let staysInSettings = state.isSettingsSelected
        state = UndoHistory.restoring(past, over: state)
        state.shared.name = Workspace.emptyShared.name
        state.isSettingsSelected = staysInSettings
        let selected = selectableWorkspaces.first { $0.id == past.selectedWorkspaceId } ?? state.workspaces.first
        state.selectedWorkspaceId = staysInSettings ? nil : selected?.id
        if !staysInSettings { UserDefaults.standard.set(selected?.id.uuidString, forKey: UserDefaultsKeys.lastSelectedWorkspaceId) }
        persist()
    }

    // MARK: - Cleaning up

    /// Removes duplicates and gives their tags to the ones that stay. `replacements` maps a removed link to the kept one.
    func removeDuplicates(_ replacements: [UUID: UUID]) {
        guard !replacements.isEmpty else { return }
        let change = beginChange(tr("刪除重複的書籤", "Delete Duplicates")); defer { endChange(change) }
        let links = workspacesAndShared.flatMap { Tags.links(in: $0.items) + $0.pinnedLinks }
        var added: [UUID: [String]] = [:], details: [UUID: String] = [:]
        for link in links {
            guard let kept = replacements[link.id] else { continue }
            added[kept, default: []] += link.tags
            if !link.details.isEmpty, details[kept] == nil { details[kept] = link.details }
        }
        func merged(_ link: Link) -> Link {
            guard let tags = added[link.id] else { return link }
            var link = link
            link.tags = Tags.normalize(link.tags + tags)
            if link.details.isEmpty { link.details = details[link.id] ?? "" }
            return link
        }
        changeLinks { replacements[$0.id] == nil ? merged($0) : nil }
    }

    /// Removes links wherever they are, including pinned ones.
    func deleteLinks(ids: Set<UUID>) {
        guard !ids.isEmpty else { return }
        let change = beginChange(tr("刪除", "Delete")); defer { endChange(change) }
        changeLinks { ids.contains($0.id) ? nil : $0 }
    }

    /// Changes every link at once; `nil` removes it.
    private func changeLinks(_ transform: (Link) -> Link?) {
        for index in state.workspaces.indices {
            state.workspaces[index].items = Tags.compactMapLinks(in: state.workspaces[index].items, transform)
            state.workspaces[index].pinnedLinks = state.workspaces[index].pinnedLinks.compactMap(transform)
        }
        state.shared.items = Tags.compactMapLinks(in: state.shared.items, transform)
        persist()
    }

    /// Links that have a tag or one below it, in every workspace.
    func linkCount(withTag tag: String) -> Int {
        workspacesAndShared.flatMap { Tags.links(in: $0.items) + $0.pinnedLinks }
            .filter { $0.tags.contains { Tags.isSameOrBelow($0, tag) } }.count
    }

    /// Renames a tag and the ones below it everywhere. An existing name merges the two; `nil` removes the tag.
    func changeTag(_ tag: String, to newName: String?) {
        let new = newName.flatMap { Tags.normalize([$0]).first }
        guard newName == nil || new != nil, new != tag, linkCount(withTag: tag) > 0 else { return }
        let change = beginChange(new == nil ? tr("刪除標籤", "Delete Tag") : tr("重新命名標籤", "Rename Tag")); defer { endChange(change) }
        changeLinks { link in
            var link = link
            link.tags = Tags.replacing(tag, with: new, in: link.tags)
            return link
        }
    }

    func moveNode(id: UUID, toParentId: UUID?, index: Int) {
        let change = beginChange(tr("移動", "Move")); defer { endChange(change) }
        guard let sourceWsId = workspaceIdContaining(nodeId: id),
              let sourceWs = container(sourceWsId),
              let location = findNodeLocation(id: id, nodes: sourceWs.items) else { return }
        if let toParentId, isDescendant(nodeId: toParentId, ofAncestor: id, in: sourceWs.items) { return }

        updateWorkspace(id: sourceWsId) { workspace in
            guard let removedNode = removeNode(id: id, nodes: &workspace.items) else { return }

            var targetIndex = max(0, index)
            if location.parentId == toParentId, location.index < targetIndex {
                targetIndex -= 1
            }

            insertNode(removedNode, parentId: toParentId, index: targetIndex, nodes: &workspace.items)
        }
    }

    func moveNodeToWorkspace(id: UUID, workspaceId: UUID) {
        moveNodeToWorkspace(id: id, workspaceId: workspaceId, parentId: nil, index: nil)
    }

    func moveNodeToWorkspace(id: UUID, workspaceId: UUID, parentId: UUID?, index: Int?) {
        let change = beginChange(tr("移動", "Move")); defer { endChange(change) }
        guard container(workspaceId) != nil else { return }
        guard let sourceWsId = workspaceIdContaining(nodeId: id) else { return }
        guard sourceWsId != workspaceId else {
            // Same-workspace move — delegate to moveNode if a target was provided.
            if let index {
                moveNode(id: id, toParentId: parentId, index: index)
            }
            return
        }
        if let parentId,
           let destWs = container(workspaceId),
           findNodeLocation(id: parentId, nodes: destWs.items) == nil {
            return
        }

        var removedNode: Node?
        updateWorkspace(id: sourceWsId, notify: false) { workspace in
            removedNode = removeNode(id: id, nodes: &workspace.items)
        }
        guard let node = removedNode else { return }

        updateWorkspace(id: workspaceId) { workspace in
            insertNode(node, parentId: parentId, index: index, nodes: &workspace.items)
        }
    }

    /// Whether any folder listed on screen is open.
    /// The shared section below a workspace counts as one.
    var hasExpandedFolder: Bool { (listsSharedSection && !state.isSharedCollapsed) || Self.folders(in: currentWorkspace.items + state.shared.items).contains(where: \.isExpanded) }
    var hasFolders: Bool { listsSharedSection || !Self.folders(in: currentWorkspace.items + state.shared.items).isEmpty }

    private var listsSharedSection: Bool { !isSharedSelected && !state.shared.items.isEmpty }

    /// Opens or closes the folders and shared section on screen, or those of every workspace.
    func setAllFoldersExpanded(_ isExpanded: Bool, everywhere: Bool = false) {
        func changed(_ nodes: [Node]) -> [Node] {
            nodes.map { node in
                guard case .folder(var folder) = node else { return node }
                folder.isExpanded = isExpanded
                folder.children = changed(folder.children)
                return .folder(folder)
            }
        }
        let currentId = currentWorkspace.id
        let targets = state.workspaces.indices.filter { everywhere || state.workspaces[$0].id == currentId }
        // Nodes are equal when their ids are, so comparing the states would not notice a difference.
        let all = targets.flatMap { state.workspaces[$0].items } + state.shared.items
        let changesSection = (everywhere || listsSharedSection) && state.isSharedCollapsed == isExpanded
        guard changesSection || Self.folders(in: all).contains(where: { $0.isExpanded != isExpanded }) else { return }
        if changesSection { state.isSharedCollapsed = !isExpanded }
        for index in targets { state.workspaces[index].items = changed(state.workspaces[index].items) }
        state.shared.items = changed(state.shared.items)
        persist()
    }

    private static func folders(in nodes: [Node]) -> [Folder] {
        nodes.flatMap { node -> [Folder] in
            guard case .folder(let folder) = node else { return [] }
            return [folder] + folders(in: folder.children)
        }
    }

    func setFolderExpanded(id: UUID, isExpanded: Bool) {
        if id == Workspace.sharedId {
            state.isSharedCollapsed = !isExpanded
            persist()
            return
        }
        updateNode(id: id) { node in
            switch node {
            case .folder(var folder):
                folder.isExpanded = isExpanded
                node = .folder(folder)
            case .link, .note:
                break
            }
        }
    }

    func updateLinkFaviconPath(id: UUID, path: String?) {
        if let node = nodeAcrossWorkspaces(id: id), case .link(let link) = node, link.faviconPath == path {
            return
        }
        updateNode(id: id) { node in
            switch node {
            case .link(var link):
                link.faviconPath = path
                node = .link(link)
            case .folder, .note:
                break
            }
        }
    }

    func scheduleLink(id: UUID, at date: Date) {
        updateNode(id: id) { node in
            if case .link(var link) = node {
                link.scheduledOpenAt = date
                node = .link(link)
            }
        }
    }

    func cancelSchedule(id: UUID) {
        updateNode(id: id) { node in
            if case .link(var link) = node {
                link.scheduledOpenAt = nil
                node = .link(link)
            }
        }
    }

    func allScheduledLinks() -> [ScheduledLinkRef] {
        var result: [ScheduledLinkRef] = []
        for workspace in workspacesAndShared {
            collectScheduled(in: workspace.items, workspaceId: workspace.id, into: &result)
        }
        return result
    }

    /// Includes the shared links, which are listed in every workspace.
    func scheduledLinks(in workspaceId: UUID) -> [ScheduledLinkEntry] {
        guard let workspace = container(workspaceId) else { return [] }
        var result: [ScheduledLinkEntry] = []
        let shared = workspaceId == Workspace.sharedId ? [] : state.shared.items
        collectScheduledEntries(in: workspace.items + shared, into: &result)
        return result
    }

    private func collectScheduledEntries(in nodes: [Node], into result: inout [ScheduledLinkEntry]) {
        for node in nodes {
            switch node {
            case .link(let link):
                if let fireAt = link.scheduledOpenAt {
                    result.append(ScheduledLinkEntry(link: link, fireAt: fireAt))
                }
            case .folder(let folder):
                collectScheduledEntries(in: folder.children, into: &result)
            case .note:
                break
            }
        }
    }

    private func collectScheduled(in nodes: [Node], workspaceId: UUID, into result: inout [ScheduledLinkRef]) {
        for node in nodes {
            switch node {
            case .link(let link):
                if let fireAt = link.scheduledOpenAt {
                    result.append(ScheduledLinkRef(workspaceId: workspaceId, linkId: link.id, url: link.url, fireAt: fireAt))
                }
            case .folder(let folder):
                collectScheduled(in: folder.children, workspaceId: workspaceId, into: &result)
            case .note:
                break
            }
        }
    }

    func updateLinkUrl(id: UUID, newUrl: String) {
        let change = beginChange(tr("編輯網址", "Edit Address")); defer { endChange(change) }
        updateNode(id: id) { node in
            switch node {
            case .link(var link):
                link.url = newUrl
                link.faviconPath = nil
                node = .link(link)
            case .folder, .note:
                break
            }
        }
    }

    func updateLinkTitleIfDefault(id: UUID, newTitle: String) -> Bool {
        let trimmed = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }

        guard let node = nodeById(id), case .link(let link) = node else { return false }
        let defaultTitle = URL(string: link.url)?.host ?? link.url
        guard link.title == defaultTitle else { return false }
        guard link.title != trimmed else { return false }

        updateNode(id: id) { node in
            switch node {
            case .link(var link):
                link.title = trimmed
                node = .link(link)
            case .folder, .note:
                break
            }
        }
        logger.debug("Updated title for \(link.url, privacy: .public) -> \(trimmed, privacy: .public)")
        return true
    }

    // MARK: - Pinned Links

    var canPinMore: Bool {
        currentWorkspace.pinnedLinks.count < Workspace.maxPinnedLinks
    }

    func pinnedLinkById(_ id: UUID) -> Link? {
        currentWorkspace.pinnedLinks.first(where: { $0.id == id })
    }

    func pinLink(id: UUID) {
        let change = beginChange(tr("釘選", "Pin")); defer { endChange(change) }
        guard canPinMore else { return }
        guard let node = nodeById(id), case .link(let link) = node else { return }
        guard !currentWorkspace.pinnedLinks.contains(where: { $0.id == id }) else { return }

        updateWorkspace(id: currentWorkspace.id) { workspace in
            _ = removeNode(id: id, nodes: &workspace.items)
            workspace.pinnedLinks.append(link)
        }
    }

    func unpinLink(id: UUID) {
        let change = beginChange(tr("取消釘選", "Unpin")); defer { endChange(change) }
        updateWorkspace(id: currentWorkspace.id) { workspace in
            guard let index = workspace.pinnedLinks.firstIndex(where: { $0.id == id }) else { return }
            let link = workspace.pinnedLinks.remove(at: index)
            workspace.items.append(.link(link))
        }
    }

    func updatePinnedLinkFaviconPath(id: UUID, path: String?) {
        updateWorkspace(id: currentWorkspace.id) { workspace in
            guard let index = workspace.pinnedLinks.firstIndex(where: { $0.id == id }) else { return }
            workspace.pinnedLinks[index].faviconPath = path
        }
    }

    func setLinkCustomIcon(id: UUID, icon: CustomIcon?) {
        let change = beginChange(tr("更換圖示", "Change Icon")); defer { endChange(change) }
        updateNode(id: id) { node in
            switch node {
            case .link(var link):
                link.customIcon = icon
                node = .link(link)
            case .folder, .note:
                break
            }
        }
    }

    func setNoteCustomIcon(id: UUID, icon: CustomIcon?) {
        let change = beginChange(tr("更換圖示", "Change Icon")); defer { endChange(change) }
        updateNode(id: id) { node in
            switch node {
            case .note(var note):
                note.customIcon = icon
                node = .note(note)
            case .folder, .link:
                break
            }
        }
    }

    func setFolderCustomIcon(id: UUID, icon: CustomIcon?) {
        let change = beginChange(tr("更換圖示", "Change Icon")); defer { endChange(change) }
        updateNode(id: id) { node in
            guard case .folder(var folder) = node else { return }
            folder.customIcon = icon
            node = .folder(folder)
        }
    }

    func setPinnedLinkCustomIcon(id: UUID, icon: CustomIcon?) {
        let change = beginChange(tr("更換圖示", "Change Icon")); defer { endChange(change) }
        updateWorkspace(id: currentWorkspace.id) { workspace in
            guard let index = workspace.pinnedLinks.firstIndex(where: { $0.id == id }) else { return }
            workspace.pinnedLinks[index].customIcon = icon
        }
    }

    /// Finds a node among those on screen: the current workspace and the shared bookmarks.
    func location(of nodeId: UUID) -> NodeLocation? {
        findNodeLocation(id: nodeId, nodes: currentWorkspace.items) ?? findNodeLocation(id: nodeId, nodes: state.shared.items)
    }

    func nodeById(_ id: UUID) -> Node? {
        nodeById(id, nodes: currentWorkspace.items) ?? nodeById(id, nodes: state.shared.items)
    }

    func nodeAcrossWorkspaces(id: UUID) -> Node? {
        for workspace in workspacesAndShared {
            if let node = nodeById(id, nodes: workspace.items) {
                return node
            }
        }
        return nil
    }

    func workspaceId(forNodeId id: UUID) -> UUID? {
        workspaceIdContaining(nodeId: id)
    }

    func findNode(id: UUID, in nodes: [Node]) -> Node? {
        for node in nodes {
            if node.id == id {
                return node
            }
            if case .folder(let folder) = node,
               let found = findNode(id: id, in: folder.children) {
                return found
            }
        }
        return nil
    }

    /// The nodes can come from the current workspace and the shared bookmarks at once.
    func moveNodesToWorkspace(nodeIds: [UUID], toWorkspaceId: UUID) {
        let change = beginChange(tr("移動", "Move")); defer { endChange(change) }
        guard container(toWorkspaceId) != nil else { return }
        let nodesToMove = takeNodes(nodeIds.filter { workspaceIdContaining(nodeId: $0) != toWorkspaceId })
        guard !nodesToMove.isEmpty else { return }
        updateWorkspace(id: toWorkspaceId) { workspace in
            workspace.items.append(contentsOf: nodesToMove)
        }
    }

    private func takeNodes(_ ids: [UUID]) -> [Node] {
        ids.compactMap { id in
            guard let owner = workspaceIdContaining(nodeId: id) else { return nil }
            var removed: Node?
            updateWorkspace(id: owner, notify: false) { removed = removeNode(id: id, nodes: &$0.items) }
            return removed
        }
    }

    @discardableResult
    func groupNodesInNewFolder(nodeIds: [UUID], folderName: String) -> UUID? {
        let change = beginChange(tr("移到新資料夾", "Move to New Folder")); defer { endChange(change) }
        guard !nodeIds.isEmpty else { return nil }

        // Find locations BEFORE removal to determine correct insertion point
        let locations = nodeIds.compactMap { location(of: $0) }
        let owners = Set(nodeIds.compactMap(workspaceIdContaining))
        let destination = owners.count == 1 ? owners.first! : currentWorkspace.id

        // Determine common parent — if all selected nodes share the same parent, use it
        let parentIds = Set(locations.map { $0.parentId })
        let hasCommonParent = parentIds.count == 1 && owners.count == 1
        let commonParentId: UUID? = hasCommonParent ? parentIds.first! : nil

        // Insertion index: earliest position among selected nodes in the common parent
        let insertionIndex: Int? = hasCommonParent ? locations.map { $0.index }.min() : nil

        let nodesToGroup = takeNodes(nodeIds)
        guard !nodesToGroup.isEmpty else { return nil }

        let folder = Folder(id: UUID(), name: folderName, children: nodesToGroup, isExpanded: true)

        updateWorkspace(id: destination) { workspace in
            insertNode(.folder(folder), parentId: commonParentId, index: insertionIndex, nodes: &workspace.items)
        }

        return folder.id
    }

    private func insertNode(_ node: Node, parentId: UUID?) {
        updateWorkspace(id: currentWorkspace.id) { workspace in
            insertNode(node, parentId: parentId, index: nil, nodes: &workspace.items)
        }
    }

    private func updateWorkspace(id: UUID, notify: Bool = true, _ mutate: (inout Workspace) -> Void) {
        if id == Workspace.sharedId {
            mutate(&state.shared)
            persist(notify: notify)
            return
        }
        guard let index = state.workspaces.firstIndex(where: { $0.id == id }) else { return }
        mutate(&state.workspaces[index])
        persist(notify: notify)
    }

    private func updateNode(id: UUID, notify: Bool = true, _ mutate: (inout Node) -> Void) {
        guard let wsId = workspaceIdContaining(nodeId: id) else { return }
        updateWorkspace(id: wsId, notify: notify) { workspace in
            _ = updateNode(id: id, nodes: &workspace.items, mutate)
        }
    }

    private func persist(notify: Bool = true) {
        saveCount += 1
        store.save(state)
        onSave?()
        if notify {
            onChange?()
        }
    }

    private func insertNode(_ node: Node, parentId: UUID?, index: Int?, nodes: inout [Node]) {
        if let parentId {
            for i in nodes.indices {
                switch nodes[i] {
                case .folder(var folder):
                    if folder.id == parentId {
                        if let index {
                            let idx = max(0, min(index, folder.children.count))
                            folder.children.insert(node, at: idx)
                        } else {
                            folder.children.append(node)
                        }
                        nodes[i] = .folder(folder)
                        return
                    }
                    insertNode(node, parentId: parentId, index: index, nodes: &folder.children)
                    nodes[i] = .folder(folder)
                case .link, .note:
                    continue
                }
            }
        } else {
            if let index {
                let idx = max(0, min(index, nodes.count))
                nodes.insert(node, at: idx)
            } else {
                nodes.append(node)
            }
        }
    }

    private func updateNode(id: UUID, nodes: inout [Node], _ mutate: (inout Node) -> Void) -> Bool {
        for index in nodes.indices {
            switch nodes[index] {
            case .link(let link):
                if link.id == id {
                    var node = nodes[index]
                    mutate(&node)
                    nodes[index] = node
                    return true
                }
            case .note(let note):
                if note.id == id {
                    var node = nodes[index]
                    mutate(&node)
                    nodes[index] = node
                    return true
                }
            case .folder(var folder):
                if folder.id == id {
                    var node = nodes[index]
                    mutate(&node)
                    nodes[index] = node
                    return true
                }
                if updateNode(id: id, nodes: &folder.children, mutate) {
                    nodes[index] = .folder(folder)
                    return true
                }
            }
        }
        return false
    }

    private func removeNode(id: UUID, nodes: inout [Node]) -> Node? {
        for index in nodes.indices {
            switch nodes[index] {
            case .link(let link):
                if link.id == id {
                    return nodes.remove(at: index)
                }
            case .note(let note):
                if note.id == id {
                    return nodes.remove(at: index)
                }
            case .folder(var folder):
                if folder.id == id {
                    return nodes.remove(at: index)
                }
                if let removed = removeNode(id: id, nodes: &folder.children) {
                    nodes[index] = .folder(folder)
                    return removed
                }
            }
        }
        return nil
    }

    private func findNodeLocation(id: UUID, nodes: [Node], parentId: UUID? = nil) -> NodeLocation? {
        for (index, node) in nodes.enumerated() {
            switch node {
            case .link(let link):
                if link.id == id {
                    return NodeLocation(parentId: parentId, index: index)
                }
            case .note(let note):
                if note.id == id {
                    return NodeLocation(parentId: parentId, index: index)
                }
            case .folder(let folder):
                if folder.id == id {
                    return NodeLocation(parentId: parentId, index: index)
                }
                if let location = findNodeLocation(id: id, nodes: folder.children, parentId: folder.id) {
                    return location
                }
            }
        }
        return nil
    }

    private func isDescendant(nodeId: UUID, in potentialAncestorId: UUID) -> Bool {
        guard let ancestor = nodeById(potentialAncestorId, nodes: currentWorkspace.items) else { return false }
        return containsNode(nodeId, within: ancestor)
    }

    private func isDescendant(nodeId: UUID, ofAncestor ancestorId: UUID, in nodes: [Node]) -> Bool {
        guard let ancestor = nodeById(ancestorId, nodes: nodes) else { return false }
        return containsNode(nodeId, within: ancestor)
    }

    private func workspaceIdContaining(nodeId: UUID) -> UUID? {
        for workspace in workspacesAndShared {
            if findNodeLocation(id: nodeId, nodes: workspace.items) != nil {
                return workspace.id
            }
        }
        return nil
    }

    private func nodeById(_ id: UUID, nodes: [Node]) -> Node? {
        for node in nodes {
            switch node {
            case .link(let link):
                if link.id == id { return node }
            case .note(let note):
                if note.id == id { return node }
            case .folder(let folder):
                if folder.id == id { return node }
                if let found = nodeById(id, nodes: folder.children) {
                    return found
                }
            }
        }
        return nil
    }

    private func containsNode(_ id: UUID, within node: Node) -> Bool {
        switch node {
        case .link(let link):
            return link.id == id
        case .note(let note):
            return note.id == id
        case .folder(let folder):
            if folder.id == id { return true }
            return folder.children.contains(where: { containsNode(id, within: $0) })
        }
    }
}
