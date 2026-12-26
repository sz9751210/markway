import Foundation

struct TagCount: Equatable {
    let tag: String
    let count: Int
}

/// One entry of the tag bar.
struct TagBarItem: Equatable {
    enum State { case off, open, on }

    /// The full tag, such as "開發/前端".
    let tag: String
    let count: Int
    let depth: Int
    let hasChildren: Bool
    /// `open` means a tag below this one is picked.
    let state: State
    /// Whether the levels below it are listed.
    var isExpanded = false

    var name: String { Tags.levels(tag).last ?? tag }
}

/// A tag can have levels separated by "/", such as "開發/前端". A tag includes everything below it.
enum Tags {
    static func levels(_ tag: String) -> [String] {
        tag.split(whereSeparator: { $0 == "/" || $0 == "／" })
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    /// "a/b/c" gives ["a", "a/b", "a/b/c"].
    static func withAncestors(_ tag: String) -> [String] {
        let levels = levels(tag)
        return levels.indices.map { levels[...$0].joined(separator: "/") }
    }

    static func parent(of tag: String) -> String? {
        withAncestors(tag).dropLast().last
    }

    static func isBelow(_ tag: String, _ ancestor: String) -> Bool {
        tag.hasPrefix(ancestor + "/")
    }

    /// Trims, drops leading `#`, and removes case-insensitive duplicates, keeping the first spelling.
    static func normalize(_ raw: [String]) -> [String] {
        var seen: Set<String> = []
        return raw.compactMap { value in
            let tag = levels(String(
                value
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .drop(while: { $0 == "#" || $0 == "＃" })
            )).joined(separator: "/")
            guard !tag.isEmpty, seen.insert(tag.lowercased()).inserted else { return nil }
            return tag
        }
    }

    static func isSameOrBelow(_ tag: String, _ ancestor: String) -> Bool {
        let (tag, ancestor) = (tag.lowercased(), ancestor.lowercased())
        return tag == ancestor || isBelow(tag, ancestor)
    }

    /// Changes `old` and the tags below it. `nil` removes them.
    static func replacing(_ old: String, with new: String?, in tags: [String]) -> [String] {
        normalize(tags.compactMap { tag in
            guard isSameOrBelow(tag, old) else { return tag }
            return new.map { ([$0] + levels(tag).dropFirst(levels(old).count)).joined(separator: "/") }
        })
    }

    static func mapLinks(in nodes: [Node], _ transform: (Link) -> Link) -> [Node] {
        compactMapLinks(in: nodes, transform)
    }

    /// Links for which `transform` gives `nil` are left out; folders and notes stay.
    static func compactMapLinks(in nodes: [Node], _ transform: (Link) -> Link?) -> [Node] {
        nodes.compactMap { node in
            switch node {
            case .link(let link): return transform(link).map(Node.link)
            case .note: return node
            case .folder(var folder):
                folder.children = compactMapLinks(in: folder.children, transform)
                return .folder(folder)
            }
        }
    }

    static func links(in nodes: [Node]) -> [Link] {
        nodes.flatMap { node -> [Link] in
            switch node {
            case .link(let link): return [link]
            case .folder(let folder): return links(in: folder.children)
            case .note: return []
            }
        }
    }

    /// Tags used in `nodes`, most used first.
    /// Number of links for each tag and each level above it. A link counts once per tag.
    static func counts(in nodes: [Node]) -> [TagCount] {
        var display: [String: String] = [:]
        var counts: [String: Int] = [:]
        for link in links(in: nodes) {
            var counted: Set<String> = []
            for tag in link.tags.flatMap(withAncestors) {
                let key = tag.lowercased()
                guard counted.insert(key).inserted else { continue }
                if display[key] == nil { display[key] = tag }
                counts[key, default: 0] += 1
            }
        }
        return counts
            .map { TagCount(tag: display[$0.key] ?? $0.key, count: $0.value) }
            .sorted {
                $0.count != $1.count
                    ? $0.count > $1.count
                    : $0.tag.localizedStandardCompare($1.tag) == .orderedAscending
            }
    }

    /// Adds `tags` to the given links, and to every link inside the given folders.
    /// Top-level tags, plus the levels below each tag that is picked. `picked` holds lowercased tags.
    /// With `expanded` (lowercased), only those tags and the ones above a picked tag list what is below them.
    static func barItems(_ counts: [TagCount], picked: Set<String>, expanded: Set<String>? = nil) -> [TagBarItem] {
        let children = Dictionary(grouping: counts) { parent(of: $0.tag)?.lowercased() ?? "" }
        func items(under parent: String, depth: Int) -> [TagBarItem] {
            (children[parent] ?? []).flatMap { entry -> [TagBarItem] in
                let key = entry.tag.lowercased()
                let state: TagBarItem.State = picked.contains(key) ? .on
                    : picked.contains { isBelow($0, key) } ? .open : .off
                let isExpanded = expanded.map { $0.contains(key) || state == .open } ?? (state != .off)
                let item = TagBarItem(tag: entry.tag, count: entry.count, depth: depth,
                                      hasChildren: children[key] != nil, state: state, isExpanded: isExpanded)
                return [item] + (isExpanded ? items(under: key, depth: depth + 1) : [])
            }
        }
        return items(under: "", depth: 0)
    }

    /// Picking a tag replaces the ones above and below it, which it narrows or widens.
    /// Unpicking a tag goes back up one level. Tags are lowercased.
    static func toggling(_ key: String, in picked: Set<String>) -> Set<String> {
        var result = picked
        if result.remove(key) != nil {
            if let parent = parent(of: key), !result.contains(where: { isBelow($0, parent) }) {
                result.insert(parent)
            }
            return result
        }
        result = result.filter { !isBelow($0, key) && !isBelow(key, $0) }
        result.insert(key)
        return result
    }

    static func adding(_ tags: [String], to ids: Set<UUID>, in nodes: [Node], inherited: Bool = false) -> [Node] {
        nodes.map { node in
            let isTarget = inherited || ids.contains(node.id)
            switch node {
            case .link(var link):
                guard isTarget else { return node }
                link.tags = normalize(link.tags + tags)
                return .link(link)
            case .folder(var folder):
                folder.children = adding(tags, to: ids, in: folder.children, inherited: isTarget)
                return .folder(folder)
            case .note:
                return node
            }
        }
    }
}
