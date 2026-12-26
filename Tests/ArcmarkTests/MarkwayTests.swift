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
        XCTAssertEqual(titles(NodeFiltering.filter(nodes: nodes, query: NodeQuery("", exactTags: ["Work"]))), ["Jira"])
        XCTAssertEqual(titles(NodeFiltering.filter(nodes: nodes, query: NodeQuery("", exactTags: ["wor"]))), [])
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
