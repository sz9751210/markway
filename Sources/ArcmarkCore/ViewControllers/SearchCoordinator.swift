//
//  SearchCoordinator.swift
//  Arcmark
//

import AppKit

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
        let key = tag.lowercased()
        if selectedTags.remove(key) == nil { selectedTags.insert(key) }
        onQueryChanged?(currentQuery)
    }

    /// Forgets picked tags that no longer exist, without notifying.
    func keepOnlyTags(_ available: [String]) {
        selectedTags.formIntersection(available.map { $0.lowercased() })
    }

    func filter(nodes: [Node]) -> [Node] {
        NodeFiltering.filter(nodes: nodes, query: query)
    }

    /// Checks if search is currently active
    var isSearchActive: Bool { !query.isEmpty }

    private var query: NodeQuery {
        NodeQuery(currentQuery, exactTags: selectedTags)
    }
}
