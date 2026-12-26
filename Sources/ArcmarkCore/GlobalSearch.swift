import Foundation

/// A link or note found by the search window.
struct SearchHit {
    let node: Node
    let workspaceId: UUID
    let workspaceName: String

    var title: String { node.displayName }
}

enum GlobalSearch {
    /// Best match first. Without text: what the current workspace lists.
    static func hits(_ text: String, in workspaces: [Workspace], currentId: UUID) -> [SearchHit] {
        let query = NodeQuery(text)
        // The current workspace wins between equally good matches, then the shared bookmarks.
        func order(_ id: UUID) -> Int { id == currentId ? 0 : id == Workspace.sharedId ? 1 : 2 }
        let ordered = workspaces.enumerated().sorted { (order($0.element.id), $0.offset) < (order($1.element.id), $1.offset) }.map(\.element)
        let hits = ordered.filter { !query.isEmpty || order($0.id) < 2 }.flatMap { workspace in
            (workspace.pinnedLinks.map(Node.link) + leaves(workspace.items))
                .filter { matches($0, query) }
                .map { SearchHit(node: $0, workspaceId: workspace.id, workspaceName: workspace.name) }
        }
        guard let first = query.words.first else { return hits }
        func rank(_ hit: SearchHit) -> Int {
            let title = hit.title.lowercased()
            return title.hasPrefix(first) ? 0 : query.words.allSatisfy(title.contains) ? 1 : 2
        }
        return hits.enumerated().map { (rank: rank($0.element), index: $0.offset, hit: $0.element) }
            .sorted { ($0.rank, $0.index) < ($1.rank, $1.index) }.map(\.hit)
    }

    private static func matches(_ node: Node, _ query: NodeQuery) -> Bool {
        switch node {
        case .link(let link): return query.matches(link)
        case .note(let note): return query.matches(note)
        case .folder: return false
        }
    }

    private static func leaves(_ nodes: [Node]) -> [Node] {
        nodes.flatMap { node -> [Node] in
            if case .folder(let folder) = node { return leaves(folder.children) }
            return [node]
        }
    }
}
