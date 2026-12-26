import AppKit

/// Asks for tags in a token field that completes from existing tags.
@MainActor
final class TagEditor: NSObject, NSTokenFieldDelegate {
    private let suggestions: [String]

    private init(suggestions: [String]) {
        self.suggestions = suggestions
    }

    /// Returns the entered tags, or `nil` if cancelled.
    static func run(title: String, message: String, tags: [String], suggestions: [String]) -> [String]? {
        let editor = TagEditor(suggestions: suggestions)
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: "儲存")
        alert.addButton(withTitle: "取消")

        let field = NSTokenField(frame: NSRect(x: 0, y: 0, width: 300, height: 48))
        field.tokenizingCharacterSet = CharacterSet(charactersIn: ",，、\n")
        field.completionDelay = 0.1
        field.delegate = editor
        field.objectValue = tags
        alert.accessoryView = field
        alert.window.initialFirstResponder = field

        return withExtendedLifetime(editor) {
            guard alert.runModal() == .alertFirstButtonReturn else { return nil }
            // Commit text that has not become a token yet.
            field.validateEditing()
            let values = field.objectValue as? [Any] ?? []
            return Tags.normalize(values.compactMap { $0 as? String })
        }
    }

    func tokenField(_ tokenField: NSTokenField, completionsForSubstring substring: String,
                    indexOfToken tokenIndex: Int,
                    indexOfSelectedItem selectedIndex: UnsafeMutablePointer<Int>?) -> [Any]? {
        selectedIndex?.pointee = -1
        return suggestions.filter { $0.lowercased().hasPrefix(substring.lowercased()) }
    }
}
