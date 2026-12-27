import Foundation

/// Writes bookmarks as the HTML file that browsers import.
enum BookmarkExporter {
    /// One workspace becomes the top level; several become a folder each. Notes are left out, as the format has none.
    static func html(for workspaces: [Workspace]) -> String {
        var lines = [
            "<!DOCTYPE NETSCAPE-Bookmark-file-1>",
            "<META HTTP-EQUIV=\"Content-Type\" CONTENT=\"text/html; charset=UTF-8\">",
            "<TITLE>Bookmarks</TITLE>",
            "<H1>Bookmarks</H1>",
            "<DL><p>"
        ]
        for workspace in workspaces {
            let nodes = workspace.pinnedLinks.map(Node.link) + workspace.items
            if workspaces.count == 1 {
                append(nodes, depth: 1, to: &lines)
            } else {
                append([.folder(Folder(id: workspace.id, name: workspace.name, children: nodes, isExpanded: true))], depth: 1, to: &lines)
            }
        }
        lines.append("</DL><p>")
        return lines.joined(separator: "\n") + "\n"
    }

    static func linkCount(in workspaces: [Workspace]) -> Int {
        workspaces.reduce(0) { $0 + $1.pinnedLinks.count + Tags.links(in: $1.items).count }
    }

    private static func append(_ nodes: [Node], depth: Int, to lines: inout [String]) {
        let indent = String(repeating: "    ", count: depth)
        for node in nodes {
            switch node {
            case .link(let link):
                // Firefox and Raindrop read TAGS; other browsers ignore it.
                let tags = link.tags.isEmpty ? "" : " TAGS=\"\(escape(link.tags.joined(separator: ",")))\""
                lines.append("\(indent)<DT><A HREF=\"\(escape(link.url))\"\(tags)>\(escape(link.title))</A>")
                if !link.details.isEmpty { lines.append("\(indent)<DD>\(escape(link.details))") }
            case .folder(let folder):
                lines.append("\(indent)<DT><H3>\(escape(folder.name))</H3>")
                lines.append("\(indent)<DL><p>")
                append(folder.children, depth: depth + 1, to: &lines)
                lines.append("\(indent)</DL><p>")
            case .note:
                break
            }
        }
    }

    private static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .components(separatedBy: .newlines).joined(separator: " ")
    }
}

/// Everything needed to recreate the app's data on this or another Mac.
struct Backup: Codable {
    static let currentFormat = 1

    var markwayBackup = Backup.currentFormat
    var createdAt = Date()
    var state: AppState
    /// Note text by note id.
    var notes: [String: String]

    enum ReadError: LocalizedError {
        case notABackup, tooNew, empty

        var errorDescription: String? {
            switch self {
            case .notABackup: return tr("這不是 Markway 的備份檔，或檔案已損壞。", "This is not a Markway backup, or the file is damaged.")
            case .tooNew: return tr("這個備份來自較新的 Markway，請先更新。", "This backup comes from a newer version of Markway. Update first.")
            case .empty: return tr("這個備份裡沒有工作區。", "This backup has no workspaces.")
            }
        }
    }

    func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(self)
    }

    static func read(_ data: Data) throws -> Backup {
        struct Header: Decodable { let markwayBackup: Int }
        guard let header = try? JSONDecoder().decode(Header.self, from: data) else { throw ReadError.notABackup }
        guard header.markwayBackup <= currentFormat else { throw ReadError.tooNew }
        guard let backup = try? JSONDecoder().decode(Backup.self, from: data) else { throw ReadError.notABackup }
        guard !backup.state.workspaces.isEmpty else { throw ReadError.empty }
        return backup
    }
}
