import AppKit
import XCTest
@testable import ArcmarkCore

final class MarkwayTests: XCTestCase {
    private func makeModel() -> (AppModel, DataStore) {
        // Otherwise the page another test ended on would be restored.
        UserDefaults.standard.removeObject(forKey: UserDefaultsKeys.lastSelectedWorkspaceId)
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("markway-\(UUID().uuidString)")
        let store = DataStore(baseDirectory: dir)
        return (AppModel(store: store), store)
    }

    private func link(_ title: String, _ url: String = "https://example.com", tags: [String] = []) -> Node {
        .link(Link(id: UUID(), title: title, url: url, tags: tags))
    }

    private func titles(_ nodes: [Node]) -> [String] { Tags.links(in: nodes).map(\.title) }

    // MARK: - Tags

    func testNormalizeTags() {
        XCTAssertEqual(Tags.normalize([" #work ", "Work", "", "#", "＃公司", "a b"]), ["work", "公司", "a b"])
    }

    func testTagCountsAreCaseInsensitiveAndSorted() {
        let nodes: [Node] = [link("1", tags: ["b"]), link("2", tags: ["Docs"]),
                             .folder(Folder(id: UUID(), name: "F", children: [link("3", tags: ["docs", "a"])], isExpanded: false))]
        XCTAssertEqual(Tags.counts(in: nodes), [TagCount(tag: "Docs", count: 2), TagCount(tag: "a", count: 1), TagCount(tag: "b", count: 1)])
    }

    func testAddTagsToFolderReachesNestedLinksOnly() {
        let (model, _) = makeModel()
        let outer = model.addFolder(name: "Outer", parentId: nil)
        let inner = model.addFolder(name: "Inner", parentId: outer)
        let nested = model.addLink(urlString: "https://a.com", title: "Nested", parentId: inner)
        let outside = model.addLink(urlString: "https://b.com", title: "Outside", parentId: nil)
        model.setLinkTags(id: nested, tags: ["old"])
        model.addTags(["new", "OLD"], toNodeIds: [outer])
        guard case .link(let a)? = model.nodeById(nested), case .link(let b)? = model.nodeById(outside) else {
            return XCTFail("links missing")
        }
        XCTAssertEqual(a.tags, ["old", "new"])
        XCTAssertEqual(b.tags, [])
    }

    func testTagsSurviveSaveAndMove() {
        let (model, store) = makeModel()
        let source = model.currentWorkspace.id
        let id = model.addLink(urlString: "https://a.com", title: "A", parentId: nil)
        model.setLinkTags(id: id, tags: ["x"])
        let other = model.createWorkspace(name: "Other", colorId: .ember)
        model.selectWorkspace(id: source)
        model.moveNodesToWorkspace(nodeIds: [id], toWorkspaceId: other)
        let saved = store.load().workspaces.first { $0.id == other }
        XCTAssertEqual(Tags.links(in: saved?.items ?? []).first?.tags, ["x"])
    }

    // MARK: - Search

    func testSearchByTagTextAndURL() {
        let nodes = [link("Jira", "https://jira.corp.com", tags: ["work", "tools"]), link("News", "https://news.com", tags: ["home"]), link("Plain")]
        XCTAssertEqual(titles(NodeFiltering.filter(nodes: nodes, query: "#wor")), ["Jira"])
        XCTAssertEqual(titles(NodeFiltering.filter(nodes: nodes, query: "#work #home")), [])
        XCTAssertEqual(titles(NodeFiltering.filter(nodes: nodes, query: "#work news")), [])
        XCTAssertEqual(titles(NodeFiltering.filter(nodes: nodes, query: "corp")), ["Jira"])
        XCTAssertEqual(titles(NodeFiltering.filter(nodes: nodes, query: "#")), ["Jira", "News", "Plain"])
        XCTAssertEqual(titles(NodeFiltering.filter(nodes: nodes, query: NodeQuery("", pickedTags: ["Work"]))), ["Jira"])
        XCTAssertEqual(titles(NodeFiltering.filter(nodes: nodes, query: NodeQuery("", pickedTags: ["wor"]))), [])
    }

    @MainActor
    func testSearchFindsOtherWorkspaces() {
        func workspace(_ name: String, _ nodes: [Node]) -> Workspace { Workspace(id: UUID(), name: name, colorId: .ember, items: nodes) }
        let home = workspace("Home", [link("Docs at home")]), work = workspace("Work", [link("Docs"), link("Mail")]), empty = workspace("Empty", [])
        let search = SearchCoordinator()
        func elsewhere() -> [WorkspaceMatches] { search.matchesElsewhere(in: [home, work, empty], current: home.id) }
        XCTAssertTrue(elsewhere().isEmpty)
        search.updateQuery("docs")
        XCTAssertEqual(elsewhere().map(\.name), ["Work"])
        XCTAssertEqual(elsewhere().flatMap { titles($0.nodes) }, ["Docs"])
        search.toggleTag("x")
        XCTAssertTrue(elsewhere().isEmpty)
        XCTAssertTrue(search.clearAll())
        XCTAssertFalse(search.isSearchActive || search.clearAll())
    }

    func testSearchWordsMatchInAnyOrderAndIncludeTags() {
        let nodes = [link("Google 雲端硬碟", "https://drive.google.com", tags: ["工作/文件"]), link("Google", "https://google.com")]
        XCTAssertEqual(titles(NodeFiltering.filter(nodes: nodes, query: "文件 google")), ["Google 雲端硬碟"])
        XCTAssertEqual(titles(NodeFiltering.filter(nodes: nodes, query: "google 找不到")), [])
    }

    // MARK: - Workspace groups

    private func grouped() -> (AppModel, DataStore) {
        let (model, store) = makeModel()
        model.renameWorkspace(id: model.workspaces[0].id, newName: "A")
        for name in ["B", "C", "D"] { model.createWorkspace(name: name, colorId: .ember) }
        return (model, store)
    }

    private func id(_ name: String, _ model: AppModel) -> UUID { model.workspaces.first { $0.name == name }!.id }
    private func order(_ model: AppModel) -> String { model.workspaces.map(\.name).joined() }

    func testGroupMembersStayTogether() {
        let (model, store) = grouped()
        model.setWorkspaceGroup(id: id("A", model), group: "G")
        XCTAssertEqual(order(model), "ABCD")
        model.setWorkspaceGroup(id: id("D", model), group: "G")
        XCTAssertEqual(order(model), "ADBC")
        model.reorderWorkspace(id: id("C", model), toIndex: 1)
        XCTAssertEqual(order(model), "ADCB")
        XCTAssertEqual(store.load().workspaces.map(\.group), ["G", "G", nil, nil])
        model.setWorkspaceGroup(id: id("A", model), group: nil)
        XCTAssertEqual(order(model), "DACB")
    }

    func testMovingStepsOverGroupsAndStaysInside() {
        let (model, _) = grouped()
        model.setWorkspaceGroup(id: id("B", model), group: "G")
        model.setWorkspaceGroup(id: id("C", model), group: "G")
        model.moveWorkspace(id: id("A", model), direction: .right)
        XCTAssertEqual(order(model), "BCAD")
        model.moveWorkspace(id: id("A", model), direction: .left)
        XCTAssertEqual(order(model), "ABCD")
        XCTAssertFalse(model.canMoveWorkspace(id: id("B", model), direction: .left))
        model.moveWorkspace(id: id("B", model), direction: .right)
        XCTAssertEqual(order(model), "ACBD")
        model.moveGroup("G", by: 1)
        XCTAssertEqual(order(model), "ADCB")
        XCTAssertFalse(model.canMoveGroup("G", by: 1))
    }

    func testPlacingWorkspacesAndGroups() {
        let (model, _) = grouped()
        model.setWorkspaceGroup(id: id("B", model), group: "G")
        model.setWorkspaceGroup(id: id("C", model), group: "G")
        model.toggleGroup("G")
        model.placeWorkspace(id: id("D", model), group: "G", before: id("C", model))
        XCTAssertEqual(order(model), "ABDC")
        XCTAssertTrue(model.state.collapsedGroups.isEmpty)
        // The first member leaves to the gap above its own group.
        model.placeWorkspace(id: id("B", model), group: nil, before: id("B", model))
        XCTAssertEqual(order(model), "ABDC")
        XCTAssertEqual(model.workspaces.map(\.group), [nil, nil, "G", "G"])
        model.placeWorkspace(id: id("A", model), group: nil, before: nil)
        XCTAssertEqual(order(model), "BDCA")
        model.placeWorkspace(id: id("B", model), group: "G", before: nil)
        XCTAssertEqual(order(model), "DCBA")
        model.placeGroup("G", before: nil)
        XCTAssertEqual(order(model), "ADCB")
        model.placeGroup("G", before: id("A", model))
        XCTAssertEqual(order(model), "DCBA")
        model.placeGroup("G", before: id("D", model))
        XCTAssertEqual(order(model), "DCBA")
    }

    func testDropPositions() {
        let (a, b, c, d) = (UUID(), UUID(), UUID(), UUID())
        // A, group G (B, C), collapsed group H (D): rows are 10 high.
        let blocks = [
            SidebarDrop.BlockFrame(group: nil, isCollapsed: false, firstId: a, header: nil, rows: [(a, 0...10)]),
            SidebarDrop.BlockFrame(group: "G", isCollapsed: false, firstId: b, header: 12...22, rows: [(b, 24...34), (c, 36...46)]),
            SidebarDrop.BlockFrame(group: "H", isCollapsed: true, firstId: d, header: 48...58, rows: [])
        ]
        func target(_ y: CGFloat, _ item: SidebarDragItem = .workspace(UUID())) -> [String?] {
            let names = [a: "a", b: "b", c: "c", d: "d"]
            let drop = SidebarDrop.find(for: item, y: y, in: blocks)!
            return [drop.group, drop.before.flatMap { names[$0] }]
        }
        XCTAssertEqual(target(-5), [nil, "a"])
        XCTAssertEqual(target(8), [nil, "b"])
        XCTAssertEqual(target(13), [nil, "b"])
        XCTAssertEqual(target(20), ["G", nil])
        XCTAssertEqual(target(26), ["G", "b"])
        XCTAssertEqual(target(33), ["G", "c"])
        XCTAssertEqual(target(45), ["G", nil])
        XCTAssertEqual(target(49), [nil, "d"])
        XCTAssertEqual(target(55), ["H", nil])
        XCTAssertEqual(target(90), [nil, nil])
        XCTAssertEqual(target(20, .group("H")), [nil, "b"])
        XCTAssertEqual(target(40, .group("H")), [nil, "d"])
        XCTAssertEqual(target(57, .group("G")), [nil, nil])
    }

    func testRenameMergeAndDissolveGroups() {
        let (model, _) = grouped()
        model.setWorkspaceGroup(id: id("A", model), group: "G")
        model.setWorkspaceGroup(id: id("D", model), group: "H")
        model.toggleGroup("H")
        model.renameGroup("H", to: "G")
        XCTAssertEqual(order(model), "ADBC")
        XCTAssertEqual(model.state.collapsedGroups, ["G"])
        let blocks = SidebarContent.blocks(for: model.workspaces, collapsed: ["G"], selectedId: id("D", model))
        XCTAssertEqual(blocks.map { $0.rows.map(\.name).joined() }, ["D", "B", "C"])
        XCTAssertEqual(blocks[0].total, 2)
        model.dissolveGroup("G")
        XCTAssertTrue(model.state.collapsedGroups.isEmpty && model.workspaces.allSatisfy { $0.group == nil })
        XCTAssertEqual(order(model), "ADBC")
    }

    func testQuickSwitchMatches() {
        let (model, _) = makeModel()
        model.renameWorkspace(id: model.workspaces[0].id, newName: "My Work")
        for name in ["Work", "公司", "專案 A"] { model.createWorkspace(name: name, colorId: .ember) }
        model.setWorkspaceGroup(id: id("專案 A", model), group: "公司客戶")
        func names(_ text: String) -> [String] { QuickSwitch.matches(text, in: model.workspaces).map(\.name) }
        XCTAssertEqual(names(" "), ["My Work", "Work", "公司", "專案 A"])
        XCTAssertEqual(names("work"), ["Work", "My Work"])
        XCTAssertEqual(names("公司"), ["公司", "專案 A"])
        XCTAssertEqual(names("客戶 a"), ["專案 A"])
        XCTAssertEqual(names("zzz"), [])
        XCTAssertEqual(QuickSwitch.visibleRange(count: 3, around: 2, limit: 9), 0..<3)
        XCTAssertEqual(QuickSwitch.visibleRange(count: 30, around: 29, limit: 9), 21..<30)
        XCTAssertEqual(QuickSwitch.visibleRange(count: 30, around: 15, limit: 9), 11..<20)
    }

    // MARK: - Export and backup

    func testExportedHTMLImportsBackWithFoldersAndTags() async throws {
        let odd = Node.link(Link(id: UUID(), title: "A <b> & \"c\"", url: "https://example.com/?a=1&b=2", tags: ["開發/前端", "x"], details: "Resets <weekly> & \"often\""))
        let pinned = Link(id: UUID(), title: "Pinned", url: "https://pin.example")
        let workspace = Workspace(id: UUID(), name: "Work", colorId: .ember, items: [
            .folder(Folder(id: UUID(), name: "F & G", children: [odd, .note(Note(id: UUID(), title: "Note"))], isExpanded: false)), link("Plain")
        ], pinnedLinks: [pinned])
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).html")
        func roundTrip(_ workspaces: [Workspace]) async throws -> [Node] {
            try BookmarkExporter.html(for: workspaces).write(to: file, atomically: true, encoding: .utf8)
            return try await ChromeImportService.shared.importFromChrome(fileURL: file).get().workspace.nodes
        }
        let nodes = try await roundTrip([workspace])
        XCTAssertEqual(nodes.map(\.displayName), ["Pinned", "F & G", "Plain"])
        let links = Tags.links(in: nodes)
        XCTAssertEqual(links[1].title, "A <b> & \"c\"")
        XCTAssertEqual(links[1].url, "https://example.com/?a=1&b=2")
        XCTAssertEqual(links[1].tags, ["開發/前端", "x"])
        XCTAssertEqual(links.map(\.details), ["", "Resets <weekly> & \"often\"", ""])
        XCTAssertEqual(BookmarkExporter.linkCount(in: [workspace]), 3)
        let several = try await roundTrip([workspace, workspace])
        XCTAssertEqual(several.map(\.displayName), ["Work", "Work"])
    }

    func testBackupRestoresEverythingAndKeepsPreviousData() throws {
        let (source, _) = makeModel()
        source.addSamplesIfUntouched()
        source.setWorkspaceBrowser(id: source.workspaces[1].id, bundleId: "com.example", profile: "P")
        source.setWorkspaceGroup(id: source.workspaces[0].id, group: "G")
        let note = source.addNote(title: "N", parentId: nil)
        try source.noteStorage.write(id: note, content: "hello")
        let data = try source.makeBackup().encoded()

        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let target = AppModel(store: DataStore(baseDirectory: directory))
        target.addLink(urlString: "https://old.example", title: "Old", parentId: nil)
        try target.restore(Backup.read(data))
        XCTAssertEqual(target.workspaces, source.workspaces)
        XCTAssertEqual(target.noteStorage.read(id: note), "hello")
        XCTAssertEqual(DataStore(baseDirectory: directory).load().workspaces, source.workspaces)
        let backups = try FileManager.default.contentsOfDirectory(at: directory.appendingPathComponent("Backups"), includingPropertiesForKeys: nil)
        let saved = try Backup.read(Data(contentsOf: backups.first { $0.lastPathComponent.hasPrefix("before-restore-") }!))
        XCTAssertEqual(Tags.links(in: saved.state.workspaces.flatMap(\.items)).map(\.title), ["Old"])
    }

    func testBackupRejectsOtherFiles() {
        XCTAssertThrowsError(try Backup.read(Data("{}".utf8)))
        XCTAssertThrowsError(try Backup.read(Data("{\"markwayBackup\": 99}".utf8)))
        XCTAssertThrowsError(try Backup.read(Data("<html>".utf8)))
    }

    // MARK: - Shared bookmarks

    func testSharedBookmarksOpenInTheCurrentWorkspacesBrowser() throws {
        let (model, store) = makeModel()
        let home = model.workspaces[0].id
        let calendar = model.addLink(urlString: "https://calendar.example", title: "Calendar", parentId: nil)
        let work = model.createWorkspace(name: "Work", colorId: .ocean)
        model.setWorkspaceBrowser(id: work, bundleId: "com.example.work", profile: "P")
        XCTAssertEqual(model.openingWorkspace(forNodeId: calendar).id, home)

        model.moveNodeToWorkspace(id: calendar, workspaceId: Workspace.sharedId)
        XCTAssertTrue(model.workspaces.allSatisfy(\.items.isEmpty))
        XCTAssertEqual(model.workspaces.count, 2)
        for id in [home, work] {
            model.selectWorkspace(id: id)
            XCTAssertEqual(model.openingWorkspace(forNodeId: calendar).id, id)
            XCTAssertNotNil(model.nodeById(calendar))
        }
        model.setLinkTags(id: calendar, tags: ["plan"])
        XCTAssertEqual(model.allTags, ["plan"])
        model.scheduleLink(id: calendar, at: Date().addingTimeInterval(60))
        XCTAssertEqual(model.scheduledLinks(in: home).count, 1)
        XCTAssertEqual(model.allScheduledLinks().count, 1)
        XCTAssertEqual(store.load().shared, model.state.shared)
        XCTAssertEqual(try Backup.read(model.makeBackup().encoded()).state.shared, model.state.shared)
        XCTAssertTrue(BookmarkExporter.html(for: model.workspacesAndShared).contains("calendar.example"))

        model.moveNodesToWorkspace(nodeIds: [calendar], toWorkspaceId: work)
        XCTAssertTrue(model.state.shared.items.isEmpty)
        XCTAssertEqual(model.openingWorkspace(forNodeId: calendar).id, work)
    }

    func testAddingAndGroupingInsideShared() {
        let (model, _) = makeModel()
        let folder = model.addFolder(name: "F", parentId: Workspace.sharedId)
        let nested = model.addFolder(name: "Nested", parentId: folder)
        let a = model.addLink(urlString: "https://a.example", title: "A", parentId: folder)
        let b = model.addLink(urlString: "https://b.example", title: "B", parentId: folder)
        XCTAssertTrue(model.currentWorkspace.items.isEmpty)
        XCTAssertEqual(model.location(of: nested)?.parentId, folder)
        let group = model.groupNodesInNewFolder(nodeIds: [a, b], folderName: "G")!
        XCTAssertEqual(model.location(of: group)?.parentId, folder)

        // A selection from both places is grouped in the current workspace.
        let own = model.addLink(urlString: "https://own.example", title: "Own", parentId: nil)
        let mixed = model.groupNodesInNewFolder(nodeIds: [a, own], folderName: "M")!
        XCTAssertEqual(model.workspaceId(forNodeId: mixed), model.currentWorkspace.id)
        XCTAssertEqual(model.location(of: a)?.parentId, mixed)
        model.addTags(["t"], toNodeIds: [own, b])
        XCTAssertEqual(Tags.links(in: model.workspacesAndShared.flatMap(\.items)).filter { $0.tags == ["t"] }.count, 2)
    }

    func testSharedPageManagesSharedBookmarks() throws {
        let (model, store) = makeModel()
        let home = model.workspaces[0].id
        let work = model.createWorkspace(name: "Work", colorId: .ocean)
        model.selectWorkspace(id: Workspace.sharedId)
        XCTAssertTrue(model.isSharedSelected)
        XCTAssertEqual(model.workspaces.count, 2)
        let a = model.addLink(urlString: "https://a.example", title: "A", parentId: nil)
        XCTAssertEqual(model.state.shared.items.map(\.id), [a])
        model.setWorkspaceBrowser(id: Workspace.sharedId, bundleId: "com.example.shared", profile: nil)
        XCTAssertEqual(model.openingWorkspace(forNodeId: a).browserBundleId, "com.example.shared")
        model.scheduleLink(id: a, at: Date().addingTimeInterval(60))
        XCTAssertEqual(model.scheduledLinks(in: Workspace.sharedId).count, 1)
        XCTAssertEqual(store.load().selectedWorkspaceId, Workspace.sharedId)

        // Moved to one workspace, it is gone from the shared page and from the other workspace.
        model.moveNodeToWorkspace(id: a, workspaceId: work)
        XCTAssertTrue(model.isSharedSelected)
        XCTAssertTrue(model.state.shared.items.isEmpty)
        XCTAssertEqual(model.workspaces.first { $0.id == work }?.items.map(\.id), [a])
        XCTAssertEqual(model.workspaces.first { $0.id == home }?.items.count, 0)
    }

    func testCollapsingAllFolders() {
        let (model, store) = makeModel()
        let first = model.currentWorkspace.id
        let outer = model.addFolder(name: "Outer", parentId: nil)
        model.addFolder(name: "Inner", parentId: outer)
        model.addFolder(name: "S", parentId: Workspace.sharedId)
        let second = model.createWorkspace(name: "Second", colorId: .ocean)
        model.addFolder(name: "Other", parentId: nil)
        model.selectWorkspace(id: first)
        XCTAssertTrue(model.hasExpandedFolder)
        model.setAllFoldersExpanded(false)
        XCTAssertFalse(model.hasExpandedFolder)
        XCTAssertTrue(model.state.isSharedCollapsed)
        model.setAllFoldersExpanded(true)
        XCTAssertFalse(model.state.isSharedCollapsed)
        model.selectWorkspace(id: Workspace.sharedId)
        model.setAllFoldersExpanded(false)
        XCTAssertFalse(model.state.isSharedCollapsed, "its own page does not show the section")
        XCTAssertFalse(model.hasExpandedFolder)
        model.selectWorkspace(id: second)
        XCTAssertTrue(model.hasExpandedFolder, "other workspaces are left alone")
        model.setAllFoldersExpanded(false, everywhere: true)
        XCTAssertFalse(model.hasExpandedFolder)
        let saved = store.load()
        XCTAssertTrue(saved.isSharedCollapsed)
        for case .folder(let folder) in saved.workspaces.flatMap(\.items) + saved.shared.items { XCTAssertFalse(folder.isExpanded) }
        model.setAllFoldersExpanded(true)
        XCTAssertTrue(model.hasExpandedFolder)
    }

    func testSidebarTagsStartClosed() {
        let counts = Tags.counts(in: [link("a", tags: ["dev/web/css"]), link("b", tags: ["news"])])
        func shown(_ picked: Set<String>, _ expanded: Set<String>) -> [String] { Tags.barItems(counts, picked: picked, expanded: expanded).map(\.tag) }
        XCTAssertEqual(shown([], []), ["dev", "news"])
        XCTAssertEqual(shown([], ["dev"]), ["dev", "dev/web", "news"])
        XCTAssertEqual(shown(["dev/web/css"], []), ["dev", "dev/web", "dev/web/css", "news"])
        XCTAssertEqual(shown(["dev"], []), ["dev", "news"])
    }

    func testUndoAndRedo() {
        let (model, store) = makeModel()
        XCTAssertNil(model.undoName)
        let id = model.addLink(urlString: "https://a.com", title: "A", parentId: nil)
        let note = model.addNote(title: "N", parentId: nil, content: "text")
        model.updateLinkFaviconPath(id: id, path: "/icon.png")
        model.deleteNodes(ids: [id, note])
        XCTAssertEqual(model.undoName, "刪除")
        XCTAssertEqual(model.noteStorage.read(id: note), "")
        model.undo()
        XCTAssertEqual(titles(model.currentWorkspace.items), ["A"])
        XCTAssertEqual(model.noteStorage.read(id: note), "text")
        XCTAssertEqual(store.load().workspaces[0].items.count, 2)
        model.redo()
        XCTAssertTrue(model.currentWorkspace.items.isEmpty)
        XCTAssertEqual(model.noteStorage.read(id: note), "")
        model.undo()
        model.undo()
        model.undo()
        XCTAssertTrue(model.currentWorkspace.items.isEmpty)
        XCTAssertNil(model.undoName)
        model.redo()
        XCTAssertEqual(titles(model.currentWorkspace.items), ["A"])
        model.renameNode(id: id, newName: "B")
        XCTAssertNil(model.redoName, "a new change ends redoing")
        model.undo()
        XCTAssertEqual(titles(model.currentWorkspace.items), ["A"])
    }

    func testUndoTakesNestedChangesTogether() {
        let (model, _) = makeModel()
        model.asOneChange("匯入") {
            model.addLink(urlString: "https://a.com", title: "A", parentId: nil)
            model.addLink(urlString: "https://b.com", title: "B", parentId: nil)
        }
        let first = model.currentWorkspace.id
        model.selectWorkspace(id: first)
        model.deleteNodes(ids: [UUID()])
        XCTAssertEqual(model.undoName, "匯入", "selecting and deleting nothing are not steps")
        let second = model.createWorkspace(name: "Second", colorId: .ocean)
        model.deleteWorkspace(id: second)
        model.undo()
        XCTAssertEqual(model.currentWorkspace.id, second)
        model.undo()
        model.undo()
        XCTAssertTrue(model.currentWorkspace.items.isEmpty)
    }

    func testUndoDropsSchedulesThatHavePassed() {
        let (model, _) = makeModel()
        let id = model.addLink(urlString: "https://a.com", title: "A", parentId: nil)
        model.scheduleLink(id: id, at: Date(timeIntervalSinceNow: -5))
        model.renameNode(id: id, newName: "B")
        model.cancelSchedule(id: id)
        model.undo()
        XCTAssertTrue(model.allScheduledLinks().isEmpty)
        XCTAssertEqual(titles(model.currentWorkspace.items), ["A"])
    }

    func testChangingTagsEverywhere() {
        XCTAssertEqual(Tags.replacing("dev", with: "work/code", in: ["Dev/web", "news", "devops"]), ["work/code/web", "news", "devops"])
        XCTAssertEqual(Tags.replacing("dev", with: "news", in: ["dev", "news"]), ["news"])
        XCTAssertEqual(Tags.replacing("dev", with: nil, in: ["dev/web", "x"]), ["x"])
        let (model, _) = makeModel()
        let first = model.addLink(urlString: "https://a.com", title: "A", parentId: nil)
        model.addTags(["dev/web"], toNodeIds: [first])
        let shared = model.addLink(urlString: "https://b.com", title: "B", parentId: Workspace.sharedId)
        model.addTags(["dev"], toNodeIds: [shared])
        XCTAssertEqual(model.linkCount(withTag: "dev"), 2)
        model.changeTag("dev", to: "code")
        XCTAssertEqual(Set(model.allTags), ["code", "code/web"])
        model.changeTag("code", to: "  ")
        XCTAssertEqual(model.linkCount(withTag: "code"), 2, "an empty name changes nothing")
        model.changeTag("code", to: nil)
        XCTAssertTrue(model.allTags.isEmpty)
        model.undo()
        XCTAssertEqual(model.linkCount(withTag: "code"), 2)
    }

    func testDuplicates() {
        let key = Duplicates.key
        XCTAssertEqual(key("http://www.A.com/x/?utm_source=q"), key("https://a.com/x"))
        XCTAssertFalse(key("https://a.com/x?id=1") == key("https://a.com/x?id=2"))
        XCTAssertFalse(key("https://a.com/#/one") == key("https://a.com/#/two"))
        XCTAssertFalse(key("https://a.com/X") == key("https://a.com/x"))
        let (model, _) = makeModel()
        let kept = model.addLink(urlString: "https://a.com", title: "A", parentId: nil)
        let folder = model.addFolder(name: "F", parentId: nil)
        let copy = model.addLink(urlString: "http://a.com/", title: "A2", parentId: folder)
        model.addTags(["t"], toNodeIds: [copy])
        model.addLink(urlString: "https://a.com", title: "Shared", parentId: Workspace.sharedId)
        let groups = Duplicates.groups(in: model.workspacesAndShared)
        XCTAssertEqual(groups.map { $0.entries.map(\.link.title) }, [["A", "A2"]])
        XCTAssertEqual(groups[0].entries[1].path, "F")
        model.removeDuplicates([copy: kept])
        XCTAssertEqual(Tags.links(in: model.currentWorkspace.items).map(\.tags), [["t"]])
        XCTAssertEqual(model.state.shared.items.count, 1)
        model.undo()
        XCTAssertEqual(Duplicates.groups(in: model.workspaces).count, 1)
    }

    func testAppLanguage() {
        XCTAssertTrue(AppLanguage.isChinese(["zh-Hant-TW", "en"]))
        XCTAssertTrue(AppLanguage.isChinese(["ja-JP", "zh-Hans"]))
        XCTAssertFalse(AppLanguage.isChinese(["en-TW", "zh-Hant-TW"]))
        XCTAssertFalse(AppLanguage.isChinese(["fr-FR"]))
        XCTAssertFalse(AppLanguage.isChinese([]))
        XCTAssertEqual(plural(1, "link"), "1 link")
        XCTAssertEqual(plural(0, "link"), "0 links")
    }

    @MainActor
    func testChoosingALanguage() {
        let (model, _) = makeModel()
        defer {
            AppLanguage.choice = .chinese
            XCTAssertEqual(tr("中", "en"), "中")
            // Leaves the tests' own preferences as they were.
            CFPreferencesSetAppValue("AppleLanguages" as CFString, nil, kCFPreferencesCurrentApplication)
        }
        XCTAssertEqual(AppLanguage.choice, .system)
        AppLanguage.choice = .english
        XCTAssertEqual(AppLanguage.choice, .english)
        XCTAssertEqual(tr("中", "en"), "en")
        model.languageChanged()
        XCTAssertEqual(model.state.shared.name, "Shared")
        XCTAssertEqual(DataStore.defaultWorkspaceName, "Inbox")
        XCTAssertFalse(SchedulePresets.all.isEmpty)

        func texts(_ view: NSView) -> [String] {
            ((view as? NSTextField).map { [$0.stringValue] } ?? []) + view.subviews.flatMap(texts)
        }
        func popup(_ view: NSView) -> NSPopUpButton? {
            if let popup = view as? NSPopUpButton, popup.itemTitles.contains("繁體中文") { return popup }
            return view.subviews.lazy.compactMap(popup).first
        }
        let settings = SettingsContentViewController()
        XCTAssertTrue(texts(settings.view).contains("Interface language"))
        guard let languages = popup(settings.view) else { return XCTFail("no language menu") }
        XCTAssertEqual(languages.itemTitles, ["Same as System", "繁體中文", "English"])
        XCTAssertEqual(languages.titleOfSelectedItem, "English")
        languages.selectItem(at: 1)
        _ = languages.target?.perform(languages.action, with: languages)
        XCTAssertEqual(AppLanguage.choice, .chinese)
        XCTAssertTrue(texts(SettingsContentViewController().view).contains("介面語言"))
        AppLanguage.choice = .system
        XCTAssertEqual(AppLanguage.choice, .system)
    }

    func testSharedNameFollowsTheLanguage() throws {
        let (model, _) = makeModel()
        var state = model.state
        state.shared.name = "Shared"
        let saved = try JSONDecoder().decode(AppState.self, from: JSONEncoder().encode(state))
        XCTAssertEqual(saved.shared.name, "共用")
    }

    @MainActor
    func testSharedHeaderFollowsTheWorkspace() async throws {
        let (model, _) = makeModel()
        let first = model.workspaces[0].id
        let second = model.createWorkspace(name: "B", colorId: .ocean)
        for id in [first, second, Workspace.sharedId] {
            model.addLink(urlString: "https://example.com", title: "x", workspaceId: id, parentId: nil, tags: [])
        }
        model.selectWorkspace(id: first)

        let controller = MainViewController(model: model)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 900, height: 700), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentViewController = controller
        window.setContentSize(NSSize(width: 900, height: 700))

        func all<T: NSView>(_ type: T.Type, in view: NSView) -> [T] {
            ((view as? T).map { [$0] } ?? []) + view.subviews.flatMap { all(type, in: $0) }
        }
        func headerColor() -> NSColor? {
            let header = all(NodeRowView.self, in: controller.view).first { all(NSTextField.self, in: $0).contains { $0.stringValue == "共用" } }
            return header.flatMap { all(NSImageView.self, in: $0).compactMap(\.contentTintColor).first }
        }
        // The view reloads on the main queue, which only runs while this test is suspended.
        func settle() async throws {
            window.layoutIfNeeded()
            try await Task.sleep(nanoseconds: 500_000_000)
            window.layoutIfNeeded()
        }
        try await settle()
        let color = headerColor()
        XCTAssertNotNil(color)
        model.selectWorkspace(id: second)
        try await settle()
        XCTAssertFalse(headerColor() == color)
        model.selectWorkspace(id: first)
        try await settle()
        XCTAssertEqual(headerColor(), color)
        window.close()
    }

    func testLayoutIsKeptPerWorkspace() throws {
        let (model, store) = makeModel()
        let first = model.workspaces[0].id
        let second = model.createWorkspace(name: "B", colorId: .ocean)
        model.setLayout(id: first, .grid)
        model.setLayout(id: Workspace.sharedId, .compact)
        let saved = store.load()
        XCTAssertEqual(saved.workspaces.first { $0.id == first }?.layout, .grid)
        XCTAssertNil(saved.workspaces.first { $0.id == second }?.layout)
        XCTAssertEqual(saved.shared.layout, .compact)

        // Undoing something else leaves it alone.
        model.addLink(urlString: "https://example.com", title: "x", workspaceId: second, parentId: nil, tags: [])
        model.setLayout(id: second, .compact)
        model.undo()
        XCTAssertEqual(model.workspaces.first { $0.id == second }?.layout, .compact)

        // One written by a newer version is ignored.
        let data = try JSONEncoder().encode(saved.workspaces.first { $0.id == first }!)
        let newer = String(decoding: data, as: UTF8.self).replacingOccurrences(of: "\"grid\"", with: "\"board\"")
        XCTAssertNil(try JSONDecoder().decode(Workspace.self, from: Data(newer.utf8)).layout)
    }

    @MainActor
    func testChoosingWhatRowsShow() {
        defer { RowDetail.allCases.forEach { $0.isShown = $0 != .details } }
        func all<T: NSView>(_ type: T.Type, in view: NSView) -> [T] {
            ((view as? T).map { [$0] } ?? []) + view.subviews.flatMap { all(type, in: $0) }
        }
        let row = NodeRowView(frame: NSRect(x: 0, y: 0, width: 600, height: 40))
        func shown() -> [Bool] {
            row.configure(title: "x", icon: nil, titleFont: .systemFont(ofSize: 13), showDelete: false, metrics: ListMetrics(), onDelete: nil,
                          isSelected: false, tooltipURL: "https://www.example.com/a", tags: ["dev"])
            row.layoutSubtreeIfNeeded()
            let address = all(NSTextField.self, in: row).first { $0.stringValue == "example.com" }
            return [address?.isHidden == false, all(RowTagsView.self, in: row).first?.isHidden == false]
        }
        XCTAssertEqual(shown(), [true, true])
        let menu = NSMenu()
        var changes = 0
        RowDetail.addItems(to: menu) { changes += 1 }
        let item = menu.items.first { $0.title == "網址" }!
        XCTAssertEqual(item.state, .on)
        _ = item.target?.perform(item.action)
        XCTAssertEqual(changes, 1)
        XCTAssertEqual(shown(), [false, true])
        RowDetail.tags.isShown = false
        XCTAssertEqual(shown(), [false, false])
    }

    @MainActor
    func testFolderIcons() throws {
        let (model, store) = makeModel()
        let id = model.addFolder(name: "Videos", parentId: nil)
        func icon(_ model: AppModel) -> CustomIcon? { if case .folder(let folder)? = model.nodeById(id) { return folder.customIcon } else { return nil } }
        model.setFolderCustomIcon(id: id, icon: .sfSymbol("film.fill"))
        XCTAssertEqual(icon(AppModel(store: store)), .sfSymbol("film.fill"))
        model.renameNode(id: id, newName: "Films")
        XCTAssertEqual(icon(model), .sfSymbol("film.fill"))
        model.undo()
        model.undo()
        XCTAssertNil(icon(model))
        let old = #"{"id":"5A4ED000-0000-4000-8000-0000000000AB","name":"x","children":[],"isExpanded":false}"#
        XCTAssertNil(try JSONDecoder().decode(Folder.self, from: Data(old.utf8)).customIcon)
    }

    @MainActor
    func testSearchingIcons() {
        let all = IconPickerSymbols.groups.flatMap { $0.icons.split(separator: " ").map(String.init) }
        XCTAssertEqual(Set(all).count, all.count)
        print("symbols not on this system:", all.filter { !IconPickerConstants.sfSymbols.contains($0) })
        XCTAssertTrue(IconPickerConstants.sfSymbols.count > 800)
        XCTAssertTrue(IconPickerConstants.emojis.count > 1300)
        XCTAssertEqual(IconPickerConstants.emojis(matching: "taiwan"), ["🇹🇼"])
        XCTAssertTrue(IconPickerConstants.emojis(matching: "日本").contains("🇯🇵"))
        XCTAssertTrue(IconPickerConstants.symbols(matching: "貨幣").contains("eurosign") || IconPickerConstants.symbols(matching: "貨幣").contains("yensign"))
        XCTAssertTrue(IconPickerConstants.symbols(matching: "工作").contains("briefcase.fill"))
        XCTAssertTrue(IconPickerConstants.symbols(matching: "Film").contains("film.fill"))
        XCTAssertEqual(IconPickerConstants.symbols(matching: "no such icon"), [])
        XCTAssertTrue(IconPickerConstants.emojis(matching: "rocket").contains("🚀"))
        XCTAssertTrue(IconPickerConstants.emojis(matching: "動物").contains("🐶"))
        XCTAssertEqual(IconPickerConstants.emojis(matching: " 👩‍🚀🇹🇼 "), ["👩‍🚀", "🇹🇼"])
        XCTAssertEqual(IconPickerConstants.emojis(matching: "").count, IconPickerConstants.emojis.count)
    }

    func testDescriptions() throws {
        let (model, store) = makeModel()
        let id = model.addLink(urlString: "https://a.example", title: "Console", parentId: nil)
        model.updateLinkFaviconPath(id: id, path: "/icon.png")
        model.editLink(id: id, .init(title: "Console", url: "https://a.example", details: "Test server, reset weekly", tags: ["ops"]))
        func link(_ model: AppModel) -> Link? { if case .link(let link)? = model.nodeById(id) { return link } else { return nil } }
        XCTAssertEqual(link(model)?.details, "Test server, reset weekly")
        XCTAssertEqual(link(model)?.tags, ["ops"])
        XCTAssertEqual(link(model)?.faviconPath, "/icon.png")
        XCTAssertEqual(link(AppModel(store: store))?.details, "Test server, reset weekly")
        XCTAssertTrue(NodeQuery("RESET #ops").matches(link(model)!))
        XCTAssertFalse(NodeQuery("monthly").matches(link(model)!))
        model.undo()
        XCTAssertEqual(link(model)?.details, "")
        XCTAssertEqual(link(model)?.tags, [])

        // Written before descriptions existed.
        let old = #"{"id":"5A4ED000-0000-4000-8000-0000000000AA","title":"x","url":"https://x.example"}"#
        XCTAssertEqual(try JSONDecoder().decode(Link.self, from: Data(old.utf8)).details, "")

        // A duplicate's description is not lost.
        let other = model.addLink(urlString: "https://a.example", title: "Copy", parentId: nil)
        model.editLink(id: other, .init(title: "Copy", url: "https://a.example", details: "kept", tags: []))
        model.removeDuplicates([other: id])
        XCTAssertEqual(link(model)?.details, "kept")
    }

    @MainActor
    func testEditDialog() {
        var saved: EditDialog.Entry?
        let link = Link(id: UUID(), title: "A", url: "https://a.example", tags: ["x"], details: "old")
        let dialog = EditDialog(link: link, known: ["x", "y"]) { saved = $0 }
        XCTAssertEqual(dialog.detailsField.stringValue, "old")
        dialog.urlField.stringValue = "  "
        dialog.save()
        XCTAssertNil(saved)
        dialog.urlField.stringValue = "https://b.example/1"
        dialog.titleField.stringValue = ""
        dialog.detailsField.stringValue = " two\nlines "
        dialog.field.stringValue = "y"
        dialog.save()
        XCTAssertEqual(saved, .init(title: "b.example", url: "https://b.example/1", details: "two lines", tags: ["x", "y"]))
    }

    func testGridFrames() {
        typealias Item = GridLayout.Item
        let link = Item(isFolder: false, depth: 0), folder = Item(isFolder: true, depth: 0), inside = Item(isFolder: false, depth: 1)
        // Two columns fit, so the third starts a new line, and so does everything after a folder.
        let frames = GridLayout.frames(for: [link, link, link, folder, inside, inside, link], width: 240)
        XCTAssertEqual(frames[0].minY, frames[1].minY)
        XCTAssertTrue(frames[1].minX > frames[0].maxX && frames[1].maxX <= 240)
        XCTAssertEqual(frames[2].minX, 0)
        XCTAssertTrue(frames[2].minY > frames[0].maxY)
        XCTAssertEqual(frames[3].width, 240)
        XCTAssertTrue(frames[3].minY > frames[2].maxY)
        XCTAssertEqual(frames[4].minX, 20)
        XCTAssertEqual(frames[4].minY, frames[5].minY)
        XCTAssertTrue(frames[5].maxX <= 240)
        XCTAssertEqual(frames[6].minX, 0)
        XCTAssertTrue(frames[6].minY > frames[5].maxY)
        // Right of the last tile in a line still belongs to that line.
        XCTAssertEqual(GridLayout.nearest(to: NSPoint(x: 230, y: frames[2].maxY - 1), in: frames), 2)
        XCTAssertEqual(GridLayout.frames(for: [link], width: 0).count, 1)
    }

    func testBrowserPage() {
        XCTAssertNil(BrowserPage.script(forBrowser: "org.mozilla.firefox"))
        XCTAssertNil(BrowserPage.script(forBrowser: "a\" to quit"))
        XCTAssertTrue(BrowserPage.script(forBrowser: "com.apple.Safari")!.contains("current tab"))
        XCTAssertTrue(BrowserPage.script(forBrowser: "com.google.Chrome")!.contains("active tab"))
        XCTAssertEqual(BrowserPage.fromCopied(" https://a.com/x \n").url, "https://a.com/x")
        XCTAssertEqual(BrowserPage.fromCopied("some text").url, "")
        XCTAssertEqual(BrowserPage.fromCopied("javascript:alert(1)").url, "")
        var home = Workspace(id: UUID(), name: "Home", colorId: .ember, items: [])
        var work = Workspace(id: UUID(), name: "Work", colorId: .ocean, items: [])
        home.browserBundleId = "vivaldi"
        work.browserBundleId = "edge"
        func suggested(_ id: String?) -> UUID {
            BrowserPage.suggestedWorkspace(browserId: id, active: home, in: [home, work]) { $0.browserBundleId }
        }
        XCTAssertEqual(suggested("edge"), work.id)
        XCTAssertEqual(suggested("vivaldi"), home.id)
        XCTAssertEqual(suggested("other"), home.id)
        XCTAssertEqual(suggested(nil), home.id)
    }

    func testTagDraftAddsAndSuggests() {
        var draft = TagDraft(tags: ["Work"], known: ["開發", "開發/前端", "Work", "News", "Homework"])
        XCTAssertEqual(draft.suggestions(""), ["開發", "開發/前端", "News", "Homework"])
        XCTAssertEqual(draft.suggestions("work"), ["Homework"])
        XCTAssertEqual(draft.suggestions("#前"), ["開發/前端"])
        draft.add("news， #new/one、WORK,")
        XCTAssertEqual(draft.tags, ["Work", "News", "new/one"])
        draft.remove("Work")
        XCTAssertEqual(draft.suggestions("w").first, "Work")
        draft.add("  ")
        XCTAssertEqual(draft.tags, ["News", "new/one"])
    }

    // MARK: - Search window

    func testGlobalSearchFindsEverythingAndRanksTitles() {
        let (model, _) = makeModel()
        let home = model.workspaces[0].id
        let pinned = model.addLink(urlString: "https://pin.example", title: "Docs pinned", parentId: nil)
        model.pinLink(id: pinned)
        let work = model.createWorkspace(name: "Work", colorId: .ocean)
        let folder = model.addFolder(name: "Docs folder", parentId: nil)
        model.addLink(urlString: "https://docs.example", title: "Manual", parentId: folder)
        model.addLink(urlString: "https://a.example", title: "My docs", parentId: folder)
        model.addLink(urlString: "https://s.example", title: "Docs shared", parentId: Workspace.sharedId)
        func titles(_ text: String, _ id: UUID) -> [String] {
            GlobalSearch.hits(text, in: model.selectableWorkspaces, currentId: id).map(\.title)
        }
        XCTAssertEqual(titles("docs", work), ["Docs shared", "Docs pinned", "My docs", "Manual"])
        XCTAssertEqual(titles("docs", home), ["Docs pinned", "Docs shared", "My docs", "Manual"])
        XCTAssertEqual(titles("docs my", home), ["My docs"])
        XCTAssertEqual(titles("nothing", home), [])
        // Without text only what the current workspace lists.
        XCTAssertEqual(titles("", home), ["Docs pinned", "Docs shared"])
    }

    func testActiveWorkspaceSurvivesOpeningSettings() {
        let (model, _) = makeModel()
        let work = model.createWorkspace(name: "Work", colorId: .ocean)
        model.selectWorkspace(id: work)
        model.selectSettings()
        XCTAssertEqual(model.activeWorkspace.id, work)
        let shared = model.addLink(urlString: "https://s.example", title: "S", parentId: Workspace.sharedId)
        XCTAssertEqual(model.openingWorkspace(forNodeId: shared).id, work)
    }

    func testGlobalShortcutsAreSavedSeparately() {
        let old = GlobalShortcut.search.current
        defer { GlobalShortcut.search.save(old) }
        XCTAssertEqual(old?.displayString, "⌃⌘B")
        GlobalShortcut.search.save(nil)
        XCTAssertNil(GlobalShortcut.search.current)
        XCTAssertEqual(GlobalShortcut.toggleWindow.current?.displayString, "⇧⌘B")
    }

    func testDataSavedBeforeSharedBookmarksStillLoads() throws {
        let (model, _) = makeModel()
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(model.state)) as! [String: Any]
        json["shared"] = nil
        json["isSharedCollapsed"] = nil
        let state = try JSONDecoder().decode(AppState.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertEqual(state, model.state)
    }

    // MARK: - Samples

    func testSamplesFillOnlyAnUntouchedInstallation() {
        let (model, store) = makeModel()
        model.addSamplesIfUntouched()
        XCTAssertEqual(model.workspaces.map(\.name), ["個人", "公司"])
        XCTAssertEqual(model.currentWorkspace.name, "個人")
        XCTAssertEqual(store.load().workspaces, model.workspaces)
        let links = Tags.links(in: model.workspaces.flatMap(\.items))
        XCTAssertTrue(links.contains { $0.title == "Google" } && links.contains { $0.title == "YouTube" })
        XCTAssertTrue(links.allSatisfy { !$0.tags.isEmpty && Tags.normalize($0.tags) == $0.tags && URL(string: $0.url)?.scheme == "https" })
    }

    func testExampleWorkspaces() {
        let (model, store) = makeModel()
        let before = model.workspaces
        for template in WorkspaceTemplate.allCases {
            model.addWorkspace(from: template)
            XCTAssertEqual(model.currentWorkspace.name, template.title)
            XCTAssertEqual(model.currentWorkspace.layout, .grid)
            let links = Tags.links(in: model.currentWorkspace.items)
            XCTAssertTrue(links.count >= 10, template.title)
            XCTAssertEqual(Set(links.map(\.url)).count, links.count, template.title)
            XCTAssertTrue(links.allSatisfy { !$0.title.isEmpty && URL(string: $0.url)?.scheme == "https" }, template.title)
            for case .folder(let folder) in model.currentWorkspace.items {
                guard case .sfSymbol(let name)? = folder.customIcon else { XCTFail(folder.name); continue }
                XCTAssertNotNil(NSImage(systemSymbolName: name, accessibilityDescription: nil), name)
            }
        }
        XCTAssertEqual(store.load().workspaces, model.workspaces)
        WorkspaceTemplate.allCases.forEach { _ in model.undo() }
        XCTAssertEqual(model.workspaces, before)
    }

    func testSamplesLeaveExistingBookmarksAlone() {
        let (model, _) = makeModel()
        model.addLink(urlString: "https://example.com", title: "Mine", parentId: nil)
        let before = model.workspaces
        model.addSamplesIfUntouched()
        XCTAssertEqual(model.workspaces, before)
    }

    func testSamplesDoNotReplaceAnUnreadableFile() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appendingPathComponent("data.json")
        try Data("not json".utf8).write(to: file)
        AppModel(store: DataStore(baseDirectory: directory)).addSamplesIfUntouched()
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), "not json")
    }

    // MARK: - Tag levels

    func testNormalizeTagLevels() {
        XCTAssertEqual(Tags.normalize(["#開發 / 前端/", "開發／前端", "/", "a//b"]), ["開發/前端", "a/b"])
    }

    func testParentTagCountsEachLinkOnce() {
        let nodes = [link("1", tags: ["Dev/Web", "dev/api", "dev"]), link("2", tags: ["dev/web"]), link("3", tags: ["devops"])]
        XCTAssertEqual(Tags.counts(in: nodes), [TagCount(tag: "Dev", count: 2), TagCount(tag: "Dev/Web", count: 2),
                                                TagCount(tag: "dev/api", count: 1), TagCount(tag: "devops", count: 1)])
    }

    func testPickedParentIncludesChildrenButNotSimilarNames() {
        let nodes = [link("Top", tags: ["dev"]), link("Child", tags: ["Dev/Web"]), link("Deep", tags: ["dev/web/css"]), link("Other", tags: ["devops"])]
        func pick(_ tags: Set<String>) -> [String] { titles(NodeFiltering.filter(nodes: nodes, query: NodeQuery("", pickedTags: tags))) }
        XCTAssertEqual(pick(["dev"]), ["Top", "Child", "Deep"])
        XCTAssertEqual(pick(["dev/web"]), ["Child", "Deep"])
        XCTAssertEqual(titles(NodeFiltering.filter(nodes: nodes, query: "#dev/web")), ["Child", "Deep"])
        XCTAssertEqual(titles(NodeFiltering.filter(nodes: nodes, query: "#css")), ["Deep"])
    }

    func testTogglingTagLevels() {
        XCTAssertEqual(Tags.toggling("dev/web", in: ["dev", "news"]), ["dev/web", "news"])
        XCTAssertEqual(Tags.toggling("dev", in: ["dev/web", "devops"]), ["dev", "devops"])
        XCTAssertEqual(Tags.toggling("dev/web", in: ["dev/web"]), ["dev"])
        XCTAssertEqual(Tags.toggling("dev/web", in: ["dev/web", "dev/api"]), ["dev/api"])
        XCTAssertEqual(Tags.toggling("dev", in: ["dev"]), [])
    }

    func testTagBarOpensOnlyPickedLevels() {
        let counts = Tags.counts(in: [link("1", tags: ["dev/web/css"]), link("2", tags: ["dev/api"]), link("3", tags: ["news"])])
        XCTAssertEqual(Tags.barItems(counts, picked: []).map(\.tag), ["dev", "news"])
        XCTAssertEqual(Tags.barItems(counts, picked: ["dev"]).map(\.tag), ["dev", "dev/api", "dev/web", "news"])
        let deep = Tags.barItems(counts, picked: ["dev/web"])
        XCTAssertEqual(deep.map(\.tag), ["dev", "dev/api", "dev/web", "dev/web/css", "news"])
        XCTAssertTrue(deep[0].state == .open && deep[2].state == .on && deep[3].depth == 2)
    }

    // MARK: - Workspace browser

    func testWorkspaceBrowserIsSavedAndCleared() {
        let (model, store) = makeModel()
        let id = model.currentWorkspace.id
        model.setWorkspaceBrowser(id: id, bundleId: "com.microsoft.edgemac", profile: "Profile 2")
        var saved = store.load().workspaces[0]
        XCTAssertEqual(saved.browserBundleId, "com.microsoft.edgemac")
        XCTAssertEqual(saved.browserProfiles, ["com.microsoft.edgemac": "Profile 2"])
        model.setWorkspaceBrowser(id: id, bundleId: "com.microsoft.edgemac", profile: nil)
        saved = store.load().workspaces[0]
        XCTAssertEqual(saved.browserProfiles, [:])
        model.setWorkspaceBrowser(id: id, bundleId: nil, profile: nil)
        XCTAssertNil(store.load().workspaces[0].browserBundleId)
    }

    func testEachWorkspaceResolvesItsOwnBrowser() {
        // Safari is always installed, so this holds on any Mac.
        let work = Workspace(id: UUID(), name: "W", colorId: .ember, items: [], browserBundleId: "com.apple.Safari")
        XCTAssertEqual(BrowserManager.target(for: work), BrowserTarget(bundleId: "com.apple.Safari", profile: nil))
        let missing = Workspace(id: UUID(), name: "M", colorId: .ember, items: [], browserProfiles: ["no.such.browser": "P"], browserBundleId: "no.such.browser")
        XCTAssertEqual(BrowserManager.target(for: missing)?.bundleId, BrowserManager.resolveDefaultBrowserBundleId())
    }

    func testProfileArguments() {
        for id in ["com.google.Chrome", "com.microsoft.edgemac", "com.vivaldi.Vivaldi", "com.brave.Browser"] {
            XCTAssertEqual(BrowserManager.profileArguments(for: id, profile: "Profile 1"), ["--profile-directory=Profile 1"])
        }
        XCTAssertEqual(BrowserManager.profileArguments(for: "org.mozilla.firefox", profile: "work"), ["-P", "work"])
        XCTAssertEqual(BrowserManager.profileArguments(for: "com.apple.Safari", profile: "x"), [])
    }

    func testOldDataWithoutNewFieldsStillLoads() throws {
        let json = """
        {"id":"\(UUID().uuidString)","name":"Old","colorId":"ember","pinnedLinks":[],"browserProfiles":{"com.google.Chrome":"Default"},
         "items":[{"type":"link","link":{"id":"\(UUID().uuidString)","title":"T","url":"https://t.com"}}]}
        """
        let workspace = try JSONDecoder().decode(Workspace.self, from: Data(json.utf8))
        XCTAssertNil(workspace.browserBundleId)
        XCTAssertEqual(workspace.browserProfiles, ["com.google.Chrome": "Default"])
        XCTAssertEqual(Tags.links(in: workspace.items).first?.tags, [])
    }

    // MARK: - Import from a browser

    func testParseChromiumBookmarks() throws {
        let json = """
        {"roots":{"bookmark_bar":{"type":"folder","name":"書籤列","children":[
            {"type":"url","name":"公司","url":"https://corp.com/"},
            {"type":"folder","name":"工具","children":[{"type":"url","name":"","url":"https://tool.com/x"}]},
            {"type":"url","name":"js","url":"javascript:alert(1)"},{"type":"url","name":"s","url":"chrome://settings"}]},
          "other":{"type":"folder","name":"其他","children":[{"type":"url","name":"Other","url":"http://o.com"}]},
          "trash":{"type":"folder","name":"Trash","children":[{"type":"url","name":"Deleted","url":"http://d.com"}]}}}
        """
        let nodes = BrowserBookmarkImporter.parse(Data(json.utf8))
        XCTAssertEqual(titles(nodes), ["公司", "tool.com", "Other"])
        XCTAssertEqual(nodes.map(\.displayName), ["公司", "工具", "Other"])
        XCTAssertEqual(BrowserBookmarkImporter.parse(Data("junk".utf8)), [])
    }
}
