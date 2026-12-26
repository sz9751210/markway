import Foundation

struct TagCount: Equatable {
    let tag: String
    let count: Int
}

enum Tags {
    /// Trims, drops leading `#`, and removes case-insensitive duplicates, keeping the first spelling.
    static func normalize(_ raw: [String]) -> [String] {
        var seen: Set<String> = []
        return raw.compactMap { value in
            let tag = value
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .drop(while: { $0 == "#" || $0 == "＃" })
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !tag.isEmpty, seen.insert(tag.lowercased()).inserted else { return nil }
            return tag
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
    static func counts(in nodes: [Node]) -> [TagCount] {
        var display: [String: String] = [:]
        var counts: [String: Int] = [:]
        for tag in links(in: nodes).flatMap(\.tags) {
            let key = tag.lowercased()
            if display[key] == nil { display[key] = tag }
            counts[key, default: 0] += 1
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
