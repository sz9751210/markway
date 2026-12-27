import Foundation

// MARK: - Chrome Import Result

/// Result of a Chrome bookmark import operation
struct ChromeImportResult: Sendable {
    let workspace: ImportWorkspace
    let linksImported: Int
    let foldersImported: Int
}

// MARK: - Chrome Import Errors

/// Errors that can occur during Chrome bookmark import
enum ChromeImportError: Error {
    case fileNotFound
    case invalidHTML
    case noBookmarksFound
    case parsingFailed(String)
}

extension ChromeImportError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .fileNotFound:
            return tr("找不到選取的檔案。", "The selected file was not found.")
        case .invalidHTML:
            return tr("選取的檔案不是有效的書籤 HTML 檔。", "The selected file is not a valid bookmarks HTML file.")
        case .noBookmarksFound:
            return tr("檔案裡沒有書籤。", "The file has no bookmarks.")
        case .parsingFailed(let detail):
            return tr("無法解析書籤：\(detail)", "The bookmarks could not be read: \(detail)")
        }
    }
}

// MARK: - Chrome Import Service

final class ChromeImportService: Sendable {
    static let shared = ChromeImportService()

    private init() {}

    /// Import bookmarks from a Chrome bookmarks HTML file
    /// - Parameter fileURL: URL to the exported Chrome bookmarks HTML file
    /// - Returns: Result containing import statistics or error
    func importFromChrome(fileURL: URL) async -> Result<ChromeImportResult, ChromeImportError> {
        await Task.yield()

        return await Task.detached {
            do {
                guard FileManager.default.fileExists(atPath: fileURL.path) else {
                    return .failure(.fileNotFound)
                }

                let content = try String(contentsOf: fileURL, encoding: .utf8)

                // Validate this is a Netscape bookmark file
                guard content.contains("NETSCAPE-Bookmark-file-1") || content.contains("<DL>") || content.contains("<dl>") else {
                    return .failure(.invalidHTML)
                }

                let nodes = try self.parseBookmarksHTML(content)

                guard !nodes.isEmpty else {
                    return .failure(.noBookmarksFound)
                }

                let stats = self.countNodes(nodes)

                let workspace = ImportWorkspace(
                    name: tr("匯入的書籤", "Imported Bookmarks"),
                    colorId: .ember,
                    nodes: nodes
                )

                let result = ChromeImportResult(
                    workspace: workspace,
                    linksImported: stats.links,
                    foldersImported: stats.folders
                )

                return .success(result)

            } catch let error as ChromeImportError {
                return .failure(error)
            } catch {
                return .failure(.parsingFailed(error.localizedDescription))
            }
        }.value
    }

    // MARK: - Private Methods

    /// Parse Chrome bookmarks HTML using a line-by-line scanner with stack-based nesting
    private func parseBookmarksHTML(_ content: String) throws -> [Node] {
        // Regex patterns for matching bookmark elements
        let folderPattern = try NSRegularExpression(pattern: "<DT><H3[^>]*>(.*?)</H3>", options: .caseInsensitive)
        let linkPattern = try NSRegularExpression(pattern: "<DT><A\\s+HREF=\"([^\"]*)\"[^>]*>(.*?)</A>", options: .caseInsensitive)
        // Written by Firefox, Raindrop and this app.
        let tagsPattern = try NSRegularExpression(pattern: "^<DT><A\\s[^>]*\\bTAGS=\"([^\"]*)\"", options: .caseInsensitive)
        let dlOpenPattern = try NSRegularExpression(pattern: "<DL>", options: .caseInsensitive)
        let dlClosePattern = try NSRegularExpression(pattern: "</DL>", options: .caseInsensitive)

        // Stack-based parsing: each level is an array of nodes being built
        var stack: [[Node]] = [[]]
        // Track folder names so we can assign them when popping
        var folderNameStack: [String] = []
        // Track whether the last item was a folder header (next <DL> belongs to it)
        var pendingFolder = false
        // Track top-level folder names to flatten them
        let topLevelFolderNames: Set<String> = ["Bookmarks bar", "Other bookmarks", "Mobile bookmarks", "Bookmarks Bar",
                                               "書籤列", "其他書籤", "行動裝置書籤"]

        /// Whether a description can follow, which belongs to the link just read.
        var canDescribe = false

        let lines = content.components(separatedBy: .newlines)

        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            let range = NSRange(trimmed.startIndex..., in: trimmed)

            // A description: <DD>text, below its link
            if canDescribe, trimmed.uppercased().hasPrefix("<DD>"), case .link(var link)? = stack[stack.count - 1].last {
                link.details = decodeHTMLEntities(String(trimmed.dropFirst(4))).trimmingCharacters(in: .whitespaces)
                stack[stack.count - 1][stack[stack.count - 1].count - 1] = .link(link)
                canDescribe = false
                continue
            }
            if !trimmed.isEmpty { canDescribe = false }

            // Check for folder header: <DT><H3...>Name</H3>
            if let folderMatch = folderPattern.firstMatch(in: trimmed, range: range) {
                let nameRange = Range(folderMatch.range(at: 1), in: trimmed)!
                let folderName = decodeHTMLEntities(String(trimmed[nameRange]))
                folderNameStack.append(folderName)
                pendingFolder = true
                continue
            }

            // Check for link: <DT><A HREF="url"...>Title</A>
            if let linkMatch = linkPattern.firstMatch(in: trimmed, range: range) {
                let urlRange = Range(linkMatch.range(at: 1), in: trimmed)!
                let titleRange = Range(linkMatch.range(at: 2), in: trimmed)!
                let urlString = decodeHTMLEntities(String(trimmed[urlRange]))
                let element = String(trimmed[Range(linkMatch.range, in: trimmed)!])
                let tagsMatch = tagsPattern.firstMatch(in: element, range: NSRange(element.startIndex..., in: element))
                let tags = tagsMatch.map { decodeHTMLEntities(String(element[Range($0.range(at: 1), in: element)!])) } ?? ""
                var title = decodeHTMLEntities(String(trimmed[titleRange]))

                if title.isEmpty {
                    title = tr("未命名", "Untitled")
                }

                // Skip invalid URLs
                if urlString.isEmpty ||
                    urlString.hasPrefix("javascript:") ||
                    urlString.hasPrefix("chrome://") ||
                    URL(string: urlString) == nil {
                    continue
                }

                let link = Link(
                    id: UUID(),
                    title: title,
                    url: urlString,
                    faviconPath: nil,
                    tags: Tags.normalize(tags.components(separatedBy: ","))
                )
                stack[stack.count - 1].append(.link(link))
                canDescribe = true
                continue
            }

            // Check for <DL> - begin folder contents
            if dlOpenPattern.firstMatch(in: trimmed, range: range) != nil {
                if pendingFolder {
                    // This <DL> belongs to the pending folder
                    stack.append([])
                    pendingFolder = false
                }
                // If no pending folder, this is a top-level or structural <DL> - ignore
                continue
            }

            // Check for </DL> - end folder contents
            if dlClosePattern.firstMatch(in: trimmed, range: range) != nil {
                if stack.count > 1 && !folderNameStack.isEmpty {
                    let children = stack.removeLast()
                    let folderName = folderNameStack.removeLast()

                    // Check if this is a top-level Chrome folder to flatten
                    if stack.count == 1 && topLevelFolderNames.contains(folderName) {
                        // Flatten: add children directly to parent level
                        stack[stack.count - 1].append(contentsOf: children)
                    } else {
                        let folder = Folder(
                            id: UUID(),
                            name: folderName,
                            children: children,
                            isExpanded: false
                        )
                        stack[stack.count - 1].append(.folder(folder))
                    }
                }
                continue
            }
        }

        // Return the root-level nodes
        return stack.first ?? []
    }

    /// Decode common HTML entities in a string
    private func decodeHTMLEntities(_ string: String) -> String {
        var result = string
        result = result.replacingOccurrences(of: "&lt;", with: "<")
        result = result.replacingOccurrences(of: "&gt;", with: ">")
        result = result.replacingOccurrences(of: "&quot;", with: "\"")
        result = result.replacingOccurrences(of: "&#39;", with: "'")
        result = result.replacingOccurrences(of: "&amp;", with: "&") // must be last to avoid double-decoding
        return result
    }

    /// Count links and folders in a node array
    private func countNodes(_ nodes: [Node]) -> (links: Int, folders: Int) {
        var links = 0
        var folders = 0

        for node in nodes {
            switch node {
            case .link:
                links += 1
            case .note:
                continue
            case .folder(let folder):
                folders += 1
                let childStats = countNodes(folder.children)
                links += childStats.links
                folders += childStats.folders
            }
        }

        return (links, folders)
    }
}
