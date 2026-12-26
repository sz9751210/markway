import Foundation

/// Reads bookmarks straight from a Chromium browser profile, without exporting HTML first.
/// Only ever reads: the browser's own bookmarks are never changed.
enum BrowserBookmarkImporter {
    /// "AccountBookmarks" holds bookmarks of a signed-in account in newer Chrome versions.
    private static let fileNames = ["Bookmarks", "AccountBookmarks"]
    private static let rootKeys = ["bookmark_bar", "other", "synced"]

    static func hasBookmarks(profileDirectory: URL) -> Bool {
        fileNames.contains {
            FileManager.default.fileExists(atPath: profileDirectory.appendingPathComponent($0).path)
        }
    }

    static func load(profileDirectory: URL) throws -> [Node] {
        var nodes: [Node] = []
        for name in fileNames {
            let url = profileDirectory.appendingPathComponent(name)
            guard FileManager.default.fileExists(atPath: url.path) else { continue }
            nodes += parse(try Data(contentsOf: url))
        }
        return nodes
    }

    static func parse(_ data: Data) -> [Node] {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let roots = json["roots"] as? [String: Any] else { return [] }
        // The bookmark bar and "other" folders are flattened into the workspace.
        return rootKeys.flatMap { nodes(from: (roots[$0] as? [String: Any])?["children"]) }
    }

    private static func nodes(from value: Any?) -> [Node] {
        guard let children = value as? [[String: Any]] else { return [] }
        return children.compactMap { child in
            let name = child["name"] as? String ?? ""
            switch child["type"] as? String {
            case "folder":
                return .folder(Folder(
                    id: UUID(), name: name.isEmpty ? tr("未命名", "Untitled") : name,
                    children: nodes(from: child["children"]), isExpanded: false
                ))
            case "url":
                guard let string = child["url"] as? String,
                      let url = URL(string: string),
                      let scheme = url.scheme?.lowercased(),
                      ["http", "https", "file", "ftp"].contains(scheme) else { return nil }
                return .link(Link(id: UUID(), title: name.isEmpty ? (url.host ?? string) : name, url: string))
            default:
                return nil
            }
        }
    }
}
