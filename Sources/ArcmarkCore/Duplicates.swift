import Foundation

/// Bookmarks of one workspace that lead to the same page.
struct DuplicateGroup: Equatable {
    struct Entry: Equatable {
        let link: Link
        /// The folders it is in, such as "工作 / 文件".
        let path: String
        let isPinned: Bool
    }

    let workspaceId: UUID
    let workspaceName: String
    /// The first one is the one to keep.
    let entries: [Entry]
}

enum Duplicates {
    /// The same for addresses that differ only in http or https, "www.", a final "/" or tracking parameters.
    static func key(_ address: String) -> String {
        let trimmed = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard var parts = URLComponents(string: trimmed), let scheme = parts.scheme?.lowercased(), ["http", "https"].contains(scheme),
              var host = parts.host?.lowercased() else { return trimmed }
        if host.hasPrefix("www.") { host.removeFirst(4) }
        parts.scheme = "https"
        parts.host = host
        if let items = parts.percentEncodedQueryItems {
            let kept = items.filter { !$0.name.lowercased().hasPrefix("utm_") && !["fbclid", "gclid"].contains($0.name.lowercased()) }
            parts.percentEncodedQueryItems = kept.isEmpty ? nil : kept
        }
        while parts.percentEncodedPath.hasSuffix("/") { parts.percentEncodedPath.removeLast() }
        return parts.string ?? trimmed
    }

    /// Looks within each workspace only: the same page in two workspaces can be meant for two browsers.
    static func groups(in workspaces: [Workspace]) -> [DuplicateGroup] {
        workspaces.flatMap { workspace -> [DuplicateGroup] in
            var order: [String] = []
            var found: [String: [DuplicateGroup.Entry]] = [:]
            for entry in entries(in: workspace) {
                let key = key(entry.link.url)
                if found[key] == nil { order.append(key) }
                found[key, default: []].append(entry)
            }
            return order.compactMap { key in
                guard let entries = found[key], entries.count > 1 else { return nil }
                return DuplicateGroup(workspaceId: workspace.id, workspaceName: workspace.name, entries: entries)
            }
        }
    }

    /// Every link of a workspace, pinned ones first.
    static func entries(in workspace: Workspace) -> [DuplicateGroup.Entry] {
        func walk(_ nodes: [Node], _ path: [String]) -> [DuplicateGroup.Entry] {
            nodes.flatMap { node -> [DuplicateGroup.Entry] in
                switch node {
                case .link(let link): return [.init(link: link, path: path.joined(separator: " / "), isPinned: false)]
                case .folder(let folder): return walk(folder.children, path + [folder.name])
                case .note: return []
                }
            }
        }
        return workspace.pinnedLinks.map { .init(link: $0, path: tr("釘選", "Pin"), isPinned: true) } + walk(workspace.items, [])
    }
}
