import AppKit
import UniformTypeIdentifiers

/// Save and open dialogs for exports and backups. Each returns a message to show, or `nil` if cancelled.
@MainActor
enum ExportPanel {
    static func exportHTML(_ workspaces: [Workspace]) -> String? {
        let name = workspaces.count == 1 ? workspaces[0].name : "Markway 書籤"
        return save(name: "\(name).html", type: .html) {
            try Data(BookmarkExporter.html(for: workspaces).utf8).write(to: $0, options: .atomic)
            return "已匯出 \(BookmarkExporter.linkCount(in: workspaces)) 個連結。"
        }
    }

    static func saveBackup(of model: AppModel) -> String? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return save(name: "Markway 備份 \(formatter.string(from: Date())).json", type: .json) {
            try model.makeBackup().encoded().write(to: $0, options: .atomic)
            return "已備份 \(model.workspaces.count) 個工作區。"
        }
    }

    static func restoreBackup(into model: AppModel) -> String? {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.message = "選擇 Markway 的備份檔"
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        do {
            let backup = try Backup.read(Data(contentsOf: url))
            let links = BookmarkExporter.linkCount(in: backup.state.workspacesAndShared)
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = "要用備份取代目前的書籤嗎？"
            alert.informativeText = "備份裡有 \(backup.state.workspaces.count) 個工作區、\(links) 個連結。目前的內容會先另存一份到資料夾裡的 Backups，再被取代。"
            alert.addButton(withTitle: "還原")
            alert.addButton(withTitle: "取消")
            guard alert.runModal() == .alertFirstButtonReturn else { return nil }
            try model.restore(backup)
            return "已還原 \(backup.state.workspaces.count) 個工作區、\(links) 個連結。"
        } catch {
            return "無法還原：\(error.localizedDescription)"
        }
    }

    private static func save(name: String, type: UTType, write: (URL) throws -> String) -> String? {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [type]
        panel.nameFieldStringValue = name.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        do {
            return try write(url)
        } catch {
            return "無法儲存：\(error.localizedDescription)"
        }
    }
}
