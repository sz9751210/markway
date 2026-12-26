import XCTest
@testable import ArcmarkCore

final class MarkwayTests: XCTestCase {
    private func makeModel() -> (AppModel, DataStore) {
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
