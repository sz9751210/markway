import AppKit
import XCTest
@testable import ArcmarkCore

/// Two Macs are two models with their own data and one shared folder.
@MainActor
final class SyncTests: XCTestCase {
    private struct Mac {
        let directory: URL
        let model: AppModel
        let sync: SyncService
    }

    private func temporary() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("markway-sync-\(UUID().uuidString)")
    }

    private func makeMac(_ directory: URL? = nil) -> Mac {
        UserDefaults.standard.removeObject(forKey: UserDefaultsKeys.lastSelectedWorkspaceId)
        let directory = directory ?? temporary()
        let model = AppModel(store: DataStore(baseDirectory: directory))
        return Mac(directory: directory, model: model, sync: SyncService(model: model))
    }

    private func settle(_ macs: Mac...) async throws {
        for _ in 0..<3 {
            for mac in macs {
                mac.sync.syncNow()
                for _ in 0..<100 where mac.sync.isWorking { try await Task.sleep(nanoseconds: 10_000_000) }
            }
        }
    }

    private func outline(_ model: AppModel) -> String {
        func text(_ nodes: [Node]) -> String {
            nodes.map { node in
                switch node {
                case .link(let link): return link.title + (link.tags.isEmpty ? "" : "#" + link.tags.joined(separator: "#"))
                case .note(let note): return "note:" + note.title + "=" + model.noteStorage.read(id: note.id)
                case .folder(let folder): return folder.name + "(" + text(folder.children) + ")"
                }
            }.joined(separator: ",")
        }
        return (model.workspaces + [model.state.shared]).map { "\($0.name)[\(text($0.pinnedLinks.map(Node.link)))|\(text($0.items))]" }.joined(separator: " ")
    }

    private func workspace(_ name: String, in model: AppModel) -> Workspace? { model.workspaces.first { $0.name == name } }

    /// Two Macs with the workspaces "Home" and "Work", already synced.
    private func makePair() async throws -> (Mac, Mac, URL) {
        let a = makeMac(), b = makeMac(), folder = temporary()
        a.model.renameWorkspace(id: a.model.workspaces[0].id, newName: "Home")
        a.model.createWorkspace(name: "Work", colorId: .ocean)
        a.model.selectWorkspace(id: a.model.workspaces[0].id)
        for title in ["one", "two", "three"] { a.model.addLink(urlString: "https://\(title).com", title: title, parentId: nil) }
        try a.sync.start(in: folder, excluding: [])
        try await settle(a)
        try b.sync.start(in: folder, excluding: [])
        try await settle(a, b)
        return (a, b, folder)
    }

    func testANewMacBecomesACopy() async throws {
        let (a, b, _) = try await makePair()
        XCTAssertEqual(outline(a.model), "Home[|one,two,three] Work[|] 共用[|]")
        XCTAssertEqual(outline(b.model), outline(a.model))
        guard case .synced(_, let macs) = b.sync.status else { return XCTFail("\(b.sync.status)") }
        XCTAssertEqual(macs, 2)
    }

    func testBothChangesAreKept() async throws {
        let (a, b, _) = try await makePair()
        let ids = a.model.workspaces[0].items.map(\.id)
        a.model.setWorkspaceBrowser(id: a.model.workspaces[0].id, bundleId: "com.apple.Safari", profile: nil)
        b.model.setWorkspaceBrowser(id: b.model.workspaces[0].id, bundleId: "com.google.Chrome", profile: "Work")
        // The same link, a deletion, and additions on both sides before either hears from the other.
        a.model.renameNode(id: ids[0], newName: "ONE")
        b.model.setLinkTags(id: ids[0], tags: ["x/y"])
        a.model.deleteNode(id: ids[1])
        let folder = b.model.addFolder(name: "F", parentId: nil)
        b.model.moveNode(id: ids[2], toParentId: folder, index: 0)
        a.model.addLink(urlString: "https://s.com", title: "s", parentId: Workspace.sharedId)
        try await settle(a, b)
        XCTAssertEqual(outline(a.model), "Home[|ONE#x/y,F(three)] Work[|] 共用[|s]")
        XCTAssertEqual(outline(b.model), outline(a.model))
        XCTAssertEqual(a.model.workspaces[0].browserBundleId, "com.apple.Safari")
        XCTAssertEqual(b.model.workspaces[0].browserBundleId, "com.google.Chrome")
        let backups = try FileManager.default.contentsOfDirectory(atPath: b.directory.appendingPathComponent("Backups").path)
        XCTAssertTrue(backups.contains { $0.hasPrefix("before-sync-") })
        // Undo works again for what is done after a sync.
        a.model.deleteNode(id: ids[0])
        try await settle(a, b)
        XCTAssertFalse(outline(b.model).contains("ONE"))
        a.model.undo()
        try await settle(a, b)
        XCTAssertTrue(outline(b.model).contains("ONE#x/y"), outline(b.model))
        XCTAssertEqual(outline(b.model), outline(a.model))
    }

    func testDescriptionsAreSyncedAndNotRemovedByAnUpdate() async throws {
        let (a, b, _) = try await makePair()
        func link(_ mac: Mac) -> Link { Tags.links(in: mac.model.workspaces[0].items)[0] }
        func edit(_ mac: Mac, _ details: String) {
            let old = link(mac)
            mac.model.editLink(id: old.id, .init(title: old.title, url: old.url, details: details, tags: old.tags))
        }
        edit(a, "from a")
        try await settle(a, b)
        XCTAssertEqual(link(b).details, "from a")
        edit(b, "")
        try await settle(b, a)
        XCTAssertEqual(link(a).details, "")
        edit(a, "again")
        try await settle(a, b)

        // As left behind by a version that knows nothing of descriptions.
        for name in ["data.json", "sync.json"] {
            let file = b.directory.appendingPathComponent(name)
            var text = try String(contentsOf: file, encoding: .utf8)
            if name == "sync.json" {
                text = text.replacingOccurrences(of: ",\"knowsDetails\":true", with: "").replacingOccurrences(of: "\"knowsDetails\":true,", with: "")
                XCTAssertFalse(text.contains("knowsDetails"))
                XCTAssertTrue(text.contains("again"))
            } else {
                text = text.replacingOccurrences(of: "again", with: "")
            }
            try text.write(to: file, atomically: true, encoding: .utf8)
        }
        let updated = makeMac(b.directory)
        XCTAssertEqual(link(updated).details, "")
        try await settle(updated, a)
        XCTAssertEqual(link(updated).details, "again")
        XCTAssertEqual(link(a).details, "again")
    }

    func testFolderIconsAreSyncedAndNotRemovedByAnUpdate() async throws {
        let (a, b, _) = try await makePair()
        let id = a.model.addFolder(name: "F", parentId: nil)
        func icon(_ mac: Mac) -> CustomIcon? { if case .folder(let folder)? = mac.model.nodeById(id) { return folder.customIcon } else { return nil } }
        a.model.setFolderCustomIcon(id: id, icon: .emoji("🎬"))
        try await settle(a, b)
        XCTAssertEqual(icon(b), .emoji("🎬"))
        b.model.setFolderCustomIcon(id: id, icon: nil)
        try await settle(b, a)
        XCTAssertNil(icon(a))
        a.model.setFolderCustomIcon(id: id, icon: .sfSymbol("star.fill"))
        try await settle(a, b)

        // As left behind by a version that knows nothing of folder icons. Changed without b's sync, which would pass it on.
        AppModel(store: DataStore(baseDirectory: b.directory)).setFolderCustomIcon(id: id, icon: nil)
        let file = b.directory.appendingPathComponent("sync.json")
        var text = try String(contentsOf: file, encoding: .utf8)
        text = text.replacingOccurrences(of: ",\"knowsFolderIcons\":true", with: "").replacingOccurrences(of: "\"knowsFolderIcons\":true,", with: "")
        XCTAssertFalse(text.contains("knowsFolderIcons"))
        XCTAssertTrue(text.contains("star.fill"))
        try text.write(to: file, atomically: true, encoding: .utf8)
        let updated = makeMac(b.directory)
        XCTAssertNil(icon(updated))
        try await settle(updated, a)
        XCTAssertEqual(icon(updated), .sfSymbol("star.fill"))
        XCTAssertEqual(icon(a), .sfSymbol("star.fill"))
    }

    func testAddingToADeletedFolderKeepsIt() async throws {
        let (a, b, _) = try await makePair()
        let folder = a.model.addFolder(name: "F", parentId: nil)
        a.model.addLink(urlString: "https://old.com", title: "old", parentId: folder)
        try await settle(a, b)
        a.model.deleteNode(id: folder)
        b.model.addLink(urlString: "https://new.com", title: "new", parentId: folder)
        try await settle(a, b)
        XCTAssertEqual(outline(a.model), "Home[|one,two,three,F(new)] Work[|] 共用[|]")
        XCTAssertEqual(outline(b.model), outline(a.model))
    }

    func testOrderAndNotes() async throws {
        let (a, b, _) = try await makePair()
        let ids = a.model.workspaces[0].items.map(\.id)
        a.model.moveNode(id: ids[2], toParentId: nil, index: 0)
        b.model.selectWorkspace(id: b.model.workspaces[0].id)
        b.model.addLink(urlString: "https://four.com", title: "four", parentId: nil)
        try await settle(a, b)
        XCTAssertEqual(outline(b.model), "Home[|three,one,two,four] Work[|] 共用[|]")
        XCTAssertEqual(outline(b.model), outline(a.model))

        let note = a.model.addNote(title: "N", parentId: nil, content: "first")
        try await settle(a, b)
        XCTAssertEqual(b.model.noteStorage.read(id: note), "first")
        try b.model.noteStorage.write(id: note, content: "second")
        try await settle(b, a)
        XCTAssertEqual(a.model.noteStorage.read(id: note), "second")
        a.model.deleteNode(id: note)
        try await settle(a, b)
        XCTAssertEqual(b.model.noteStorage.read(id: note), "")
        XCTAssertEqual(outline(b.model), outline(a.model))
    }

    func testStartingWithBookmarksOnBothMacs() async throws {
        let a = makeMac(), b = makeMac(), folder = temporary()
        for (mac, tag, extra) in [(a, "fromA", "onlyA"), (b, "fromB", "onlyB")] {
            mac.model.renameWorkspace(id: mac.model.workspaces[0].id, newName: "Home")
            let inside = mac.model.addFolder(name: "F", parentId: nil)
            let link = mac.model.addLink(urlString: "https://www.same.com/", title: "same", parentId: inside)
            mac.model.setLinkTags(id: link, tags: [tag])
            mac.model.addLink(urlString: "https://\(extra).com", title: extra, parentId: nil)
        }
        b.model.setWorkspaceBrowser(id: b.model.workspaces[0].id, bundleId: "com.apple.Safari", profile: nil)
        try a.sync.start(in: folder, excluding: [])
        try await settle(a)
        try b.sync.start(in: folder, excluding: [])
        try await settle(b, a)
        XCTAssertEqual(outline(a.model), "Home[|F(same#fromA#fromB),onlyA,onlyB] 共用[|]")
        XCTAssertEqual(outline(b.model), outline(a.model))
        XCTAssertEqual(b.model.workspaces[0].browserBundleId, "com.apple.Safari")

        // Stopping keeps everything, and starting again adds nothing twice.
        b.sync.stop()
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: SyncService.syncFolder(in: folder).path).count, 1)
        b.model.addLink(urlString: "https://later.com", title: "later", parentId: nil)
        try b.sync.start(in: folder, excluding: [])
        try await settle(b, a)
        XCTAssertEqual(outline(a.model), "Home[|F(same#fromA#fromB),onlyA,onlyB,later] 共用[|]")
        XCTAssertEqual(outline(b.model), outline(a.model))
    }

    func testLeavingOutAWorkspace() async throws {
        let a = makeMac(), b = makeMac(), folder = temporary()
        a.model.renameWorkspace(id: a.model.workspaces[0].id, newName: "Home")
        let work = a.model.createWorkspace(name: "Work", colorId: .ocean)
        a.model.addLink(urlString: "https://secret.example", title: "secret", workspaceId: work, parentId: nil, tags: [])
        let moving = a.model.addLink(urlString: "https://moving.example", title: "moving", workspaceId: a.model.workspaces[0].id, parentId: nil, tags: [])!
        try a.sync.start(in: folder, excluding: [work])
        try await settle(a)
        func synced() throws -> String {
            try FileManager.default.contentsOfDirectory(at: SyncService.syncFolder(in: folder), includingPropertiesForKeys: nil).map {
                String(decoding: try JSONEncoder().encode(SyncService.DeviceFile.read(Data(contentsOf: $0)).document), as: UTF8.self)
            }.joined()
        }
        XCTAssertTrue(try synced().contains("moving"))
        XCTAssertFalse(try synced().contains("secret"))
        // The other Mac has a workspace with that name too. It stays apart.
        b.model.renameWorkspace(id: b.model.workspaces[0].id, newName: "Home")
        let otherWork = b.model.createWorkspace(name: "work ", colorId: .ocean)
        try b.sync.start(in: folder, excluding: [])
        try await settle(b)
        b.model.addLink(urlString: "https://b.example", title: "b", workspaceId: otherWork, parentId: nil, tags: [])
        try await settle(b, a)
        XCTAssertEqual(a.model.workspaces.map(\.name), ["Home", "Work"])
        XCTAssertEqual(workspace("Work", in: a.model)?.items.map(\.displayName), ["secret"])
        XCTAssertFalse(outline(b.model).contains("secret"))

        // Moving something into it takes it away from the other Mac.
        a.model.moveNodeToWorkspace(id: moving, workspaceId: work)
        try await settle(a, b)
        XCTAssertFalse(outline(b.model).contains("moving"))
        XCTAssertFalse(try synced().contains("moving"))

        // Syncing it after all combines both.
        a.sync.setExcluded([])
        try await settle(a, b)
        XCTAssertEqual(a.model.workspaces.count, 2, outline(a.model))
        XCTAssertEqual(outline(b.model), outline(a.model))
        for title in ["secret", "moving", "b"] { XCTAssertTrue(outline(b.model).contains(title), outline(b.model)) }

        // Leaving it out again deletes nothing.
        a.sync.setExcluded([a.model.workspaces[1].id])
        a.model.addLink(urlString: "https://private.example", title: "private", workspaceId: a.model.workspaces[1].id, parentId: nil, tags: [])
        try await settle(a, b)
        XCTAssertTrue(outline(b.model).contains("secret"))
        XCTAssertFalse(outline(b.model).contains("private"))
        XCTAssertTrue(outline(a.model).contains("private"))
    }

    func testLosingDataHereDeletesNothingThere() async throws {
        let (a, b, folder) = try await makePair()
        // A backup from before is restored.
        var old = a.model.makeBackup()
        old.state.workspaces[0].items = []
        try a.model.restore(old)
        XCTAssertFalse(a.sync.isOn)
        try await settle(b)
        XCTAssertEqual(outline(b.model), "Home[|one,two,three] Work[|] 共用[|]")

        // The bookmarks file is gone when the app opens.
        try await settle(b)
        try FileManager.default.removeItem(at: b.directory.appendingPathComponent("data.json"))
        let again = makeMac(b.directory)
        XCTAssertTrue(again.sync.isOn)
        try await settle(again)
        XCTAssertEqual(outline(again.model), "Home[|one,two,three] Work[|] 共用[|]")

        // It cannot be read.
        try Data("broken".utf8).write(to: b.directory.appendingPathComponent("data.json"))
        let broken = makeMac(b.directory)
        try await settle(broken)
        guard case .failed = broken.sync.status else { return XCTFail("\(broken.sync.status)") }

        // The folder is gone, then a file in it is damaged.
        let c = makeMac()
        try c.sync.start(in: folder, excluding: [])
        try await settle(c)
        XCTAssertTrue(outline(c.model).contains("one"))
        try Data("broken".utf8).write(to: SyncService.syncFolder(in: folder).appendingPathComponent("x.markwaysync"))
        try await settle(c)
        guard case .failed = c.sync.status else { return XCTFail("\(c.sync.status)") }
        XCTAssertTrue(outline(c.model).contains("one"))
        try FileManager.default.removeItem(at: folder)
        try await settle(c)
        guard case .failed = c.sync.status else { return XCTFail("\(c.sync.status)") }
        XCTAssertTrue(outline(c.model).contains("one"))
    }

    func testPositions() {
        let positions = SyncDocument.positions
        XCTAssertEqual(positions([nil, nil]), [1024, 2048])
        XCTAssertEqual(positions([1024, 2048, 3072]), [1024, 2048, 3072])
        XCTAssertEqual(positions([3072, 1024, 2048]), [0, 1024, 2048])
        XCTAssertEqual(positions([1024, nil, 2048]), [1024, 1536, 2048])
        XCTAssertEqual(positions([1, nil, 1.0000001]), [1024, 2048, 3072])
        XCTAssertEqual(positions([]), [])
        // Always in order, whatever the old ones were.
        for _ in 0..<200 {
            let result = positions((0..<12).map { _ in Bool.random() ? Double(Int.random(in: 0..<20)) : nil })
            XCTAssertEqual(result, Array(Set(result)).sorted())
        }
    }

    func testFoldersMovedIntoEachOther() {
        var state = DataStore.defaultState()
        let f = Folder(id: UUID(), name: "f", children: [], isExpanded: false), g = Folder(id: UUID(), name: "g", children: [], isExpanded: false)
        state.workspaces[0].items = [.folder(f), .folder(g)]
        var a = SyncDocument()
        a.update(from: SyncDocument.entries(of: state, excluding: []) { _ in "" }, time: 1, device: "a")
        var b = a
        func moved(_ inner: Folder, into outer: Folder) -> [SyncDocument.Entry] {
            var changed = state
            var outer = outer
            outer.children = [.folder(inner)]
            changed.workspaces[0].items = [.folder(outer)]
            return SyncDocument.entries(of: changed, excluding: []) { _ in "" }
        }
        a.update(from: moved(f, into: g), time: 2, device: "a")
        b.update(from: moved(g, into: f), time: 3, device: "b")
        a.merge(b)
        let result = a.outcome(over: state, excluding: []).state
        XCTAssertEqual(Set(SyncDocument.entries(of: result, excluding: []) { _ in "" }.map(\.id)).count, 3)
    }

    /// Random changes on three Macs that hear from each other at random times.
    func testRandomChangesEndUpTheSame() {
        struct Side { var state: AppState; var document: SyncDocument }
        for round in 0..<(ProcessInfo.processInfo.environment["SYNC_ROUNDS"].flatMap { Int($0) } ?? 60) {
            var start = DataStore.defaultState()
            start.workspaces.append(Workspace(id: UUID(), name: "W2", colorId: .ocean, items: []))
            var document = SyncDocument()
            var time: Int64 = 1
            func entries(_ state: AppState) -> [SyncDocument.Entry] { SyncDocument.entries(of: state, excluding: []) { _ in "" } }
            document.update(from: entries(start), time: time, device: "0")
            var sides = [Side](repeating: Side(state: start, document: document), count: 3)
            var added = Set<UUID>(), deleted = Set<UUID>()

            func change(_ index: Int) {
                var nodes: [(node: Node, workspace: Int)] = []
                func collect(_ list: [Node], _ workspace: Int) {
                    for node in list {
                        nodes.append((node, workspace))
                        if case .folder(let folder) = node { collect(folder.children, workspace) }
                    }
                }
                func removing(_ id: UUID, _ list: [Node]) -> [Node] {
                    list.filter { $0.id != id }.map {
                        guard case .folder(var folder) = $0 else { return $0 }
                        folder.children = removing(id, folder.children)
                        return .folder(folder)
                    }
                }
                func inserting(_ node: Node, into parent: UUID?, _ list: [Node]) -> [Node] {
                    guard let parent else {
                        var list = list
                        list.insert(node, at: Int.random(in: 0...list.count))
                        return list
                    }
                    return list.map {
                        guard case .folder(var folder) = $0 else { return $0 }
                        folder.children = folder.id == parent ? inserting(node, into: nil, folder.children) : inserting(node, into: parent, folder.children)
                        return .folder(folder)
                    }
                }
                func ids(_ node: Node) -> [UUID] {
                    if case .folder(let folder) = node { return [node.id] + folder.children.flatMap(ids) }
                    return [node.id]
                }
                for workspace in sides[index].state.workspaces.indices { collect(sides[index].state.workspaces[workspace].items, workspace) }
                let target = Int.random(in: 0..<sides[index].state.workspaces.count)
                func folders(outside node: Node?) -> [UUID?] {
                    let own = Set(node.map(ids) ?? [])
                    return [nil] + nodes.filter { if case .folder = $0.node { return $0.workspace == target && !own.contains($0.node.id) } else { return false } }.map { $0.node.id }
                }
                switch Int.random(in: 0..<10) {
                case 0..<5:
                    let id = UUID()
                    let node: Node = Bool.random() ? .link(Link(id: id, title: "\(id)", url: "https://x")) : .folder(Folder(id: id, name: "\(id)", children: [], isExpanded: false))
                    if case .link = node { added.insert(id) }
                    sides[index].state.workspaces[target].items = inserting(node, into: folders(outside: nil).randomElement()!, sides[index].state.workspaces[target].items)
                case 5..<9:
                    guard let (node, workspace) = nodes.randomElement() else { return }
                    let parent = folders(outside: node).randomElement()!
                    sides[index].state.workspaces[workspace].items = removing(node.id, sides[index].state.workspaces[workspace].items)
                    sides[index].state.workspaces[target].items = inserting(node, into: parent, sides[index].state.workspaces[target].items)
                default:
                    guard let (node, workspace) = nodes.randomElement() else { return }
                    deleted.formUnion(ids(node))
                    sides[index].state.workspaces[workspace].items = removing(node.id, sides[index].state.workspaces[workspace].items)
                }
                time += 1
                sides[index].document.update(from: entries(sides[index].state), time: time, device: "\(index)")
            }
            func hear(_ index: Int, from other: Int) {
                sides[index].document.merge(sides[other].document)
                sides[index].state = sides[index].document.outcome(over: sides[index].state, excluding: []).state
                time += 1
                sides[index].document.update(from: entries(sides[index].state), time: time, device: "\(index)")
            }
            for _ in 0..<40 {
                let index = Int.random(in: 0..<3)
                if Int.random(in: 0..<4) == 0 { hear(index, from: (index + Int.random(in: 1...2)) % 3) } else { change(index) }
            }
            for _ in 0..<4 { for index in 0..<3 { for other in 0..<3 where other != index { hear(index, from: other) } } }
            let final = sides.map { entries($0.state) }
            XCTAssertEqual(final[0], final[1], "round \(round)")
            XCTAssertEqual(final[1], final[2], "round \(round)")
            let left = Set(final[0].compactMap { UUID(uuidString: $0.id) })
            XCTAssertTrue(added.subtracting(deleted).isSubset(of: left), "round \(round) lost something")
        }
    }

    func testManyBookmarksAreFast() throws {
        var state = DataStore.defaultState()
        state.workspaces[0].items = (0..<100).map { folder in
            .folder(Folder(id: UUID(), name: "F\(folder)", children: (0..<50).map { .link(Link(id: UUID(), title: "Bookmark \($0)", url: "https://example.com/\(folder)/\($0)", tags: ["a/b"])) }, isExpanded: false))
        }
        var document = SyncDocument()
        let start = Date()
        document.update(from: SyncDocument.entries(of: state, excluding: []) { _ in "" }, time: 1, device: UUID().uuidString)
        var other = document
        other.merge(document)
        let result = document.outcome(over: state, excluding: [])
        XCTAssertEqual(Tags.links(in: result.state.workspaces[0].items).count, 5000)
        let merged = Date()
        let data = try SyncService.DeviceFile(name: "Mac", document: document).encoded()
        _ = try SyncService.DeviceFile.read(data)
        print("5000 links: merge \(merged.timeIntervalSince(start)) s, file \(Date().timeIntervalSince(merged)) s, \(data.count / 1024) KB")
        XCTAssertLessThan(Date().timeIntervalSince(start), 20)
    }
}
