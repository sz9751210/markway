import Foundation

final class NoteStorage {
    private let store: DataStore
    private let fileManager = FileManager.default
    private(set) var writeCount = 0
    var onWrite: (() -> Void)?

    init(store: DataStore) {
        self.store = store
    }

    func read(id: UUID) -> String {
        let url = store.noteFileURL(for: id)
        guard fileManager.fileExists(atPath: url.path) else { return "" }
        return (try? String(contentsOf: url, encoding: .utf8)) ?? ""
    }

    func write(id: UUID, content: String) throws {
        let url = store.noteFileURL(for: id)
        try content.data(using: .utf8)?.write(to: url, options: [.atomic])
        writeCount += 1
        onWrite?()
    }

    func delete(id: UUID) {
        let url = store.noteFileURL(for: id)
        try? fileManager.removeItem(at: url)
    }
}
