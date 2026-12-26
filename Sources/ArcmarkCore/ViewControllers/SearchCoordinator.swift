//
//  SearchCoordinator.swift
//  Arcmark
//

import AppKit

/// Search results from a workspace that is not the current one.
struct WorkspaceMatches {
    let id: UUID
    let name: String
    let nodes: [Node]
}

/// Manages search and filtering logic for nodes
@MainActor
final class SearchCoordinator {

    // MARK: - Properties

    /// Current search query
    private(set) var currentQuery: String = ""

    /// Callback triggered when the query changes
    var onQueryChanged: ((String) -> Void)?

    // MARK: - Public Methods

    /// Updates the current search query
    /// - Parameter query: The new search query
    func updateQuery(_ query: String) {
        currentQuery = query
        onQueryChanged?(query)
    }

    /// Clears the current search query
    func clearQuery() {
        updateQuery("")
    }

    /// Tags picked in the tag bar; a link must have all of them.
    private(set) var selectedTags: Set<String> = []

    func toggleTag(_ tag: String) {
        selectedTags = Tags.toggling(tag.lowercased(), in: selectedTags)
        onQueryChanged?(currentQuery)
    }

    /// Forgets picked tags that no longer exist, without notifying.
    func keepOnlyTags(_ available: [String]) {
        selectedTags.formIntersection(available.map { $0.lowercased() })
    }

    func filter(nodes: [Node]) -> [Node] {
        NodeFiltering.filter(nodes: nodes, query: query)
    }

    /// Matches in the workspaces other than `current`. Only typed text searches them, since the
    /// tags on screen belong to the current workspace.
    func matchesElsewhere(in workspaces: [Workspace], current: UUID) -> [WorkspaceMatches] {
        guard selectedTags.isEmpty, isSearchActive else { return [] }
        return workspaces.filter { $0.id != current }.compactMap { workspace in
            let nodes = filter(nodes: workspace.items)
            return nodes.isEmpty ? nil : WorkspaceMatches(id: workspace.id, name: workspace.name, nodes: nodes)
        }
    }

    /// Clears the text and picked tags. Returns false when there was nothing to clear.
    func clearAll() -> Bool {
        guard isSearchActive || !currentQuery.isEmpty else { return false }
        selectedTags = []
        updateQuery("")
        return true
    }

    /// Checks if search is currently active
    var isSearchActive: Bool { !query.isEmpty }

    private var query: NodeQuery {
        NodeQuery(currentQuery, pickedTags: selectedTags)
    }
}
