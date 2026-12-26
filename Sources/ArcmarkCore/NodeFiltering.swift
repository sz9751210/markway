import Foundation

/// A parsed search. `#word` terms match the start of a tag or of any level in it; the rest matches title or URL.
struct NodeQuery {
    let text: String
    let tagPrefixes: [String]
    /// Tags picked in the tag bar. Each matches itself and everything below it. Lowercased.
    let pickedTags: Set<String>

    init(_ raw: String, pickedTags: Set<String> = []) {
        var words: [Substring] = []
        var prefixes: [String] = []
        for word in raw.split(whereSeparator: \.isWhitespace) {
            if word.hasPrefix("#") || word.hasPrefix("＃") {
                let tag = word.dropFirst()
                if !tag.isEmpty { prefixes.append(tag.lowercased().replacingOccurrences(of: "／", with: "/")) }
            } else {
                words.append(word)
            }
        }
        text = words.joined(separator: " ").lowercased()
        tagPrefixes = prefixes
        self.pickedTags = Set(pickedTags.map { $0.lowercased() })
    }

    var isEmpty: Bool { text.isEmpty && !hasTagTerms }
    private var hasTagTerms: Bool { !tagPrefixes.isEmpty || !pickedTags.isEmpty }

    func matches(_ link: Link) -> Bool {
        let tags = link.tags.map { $0.lowercased() }
        guard pickedTags.allSatisfy({ picked in tags.contains { $0 == picked || Tags.isBelow($0, picked) } }) else { return false }
        guard tagPrefixes.allSatisfy({ prefix in tags.contains { $0.hasPrefix(prefix) || $0.contains("/" + prefix) } }) else { return false }
        return text.isEmpty || link.title.lowercased().contains(text) || link.url.lowercased().contains(text)
    }

    func matches(_ note: Note) -> Bool {
        !hasTagTerms && note.title.lowercased().contains(text)
    }
}

enum NodeFiltering {
    static func filter(nodes: [Node], query: String) -> [Node] {
        filter(nodes: nodes, query: NodeQuery(query))
    }

    static func filter(nodes: [Node], query: NodeQuery) -> [Node] {
        if query.isEmpty { return nodes }
        return nodes.compactMap { node in
            switch node {
            case .link(let link):
                return query.matches(link) ? node : nil
            case .note(let note):
                return query.matches(note) ? node : nil
            case .folder(var folder):
                let children = filter(nodes: folder.children, query: query)
                guard !children.isEmpty else { return nil }
                folder.children = children
                folder.isExpanded = true
                return .folder(folder)
            }
        }
    }
}
