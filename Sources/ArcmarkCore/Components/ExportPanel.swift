import AppKit
import UniformTypeIdentifiers

/// Save and open dialogs for exports and backups. Each returns a message to show, or `nil` if cancelled.
@MainActor
enum ExportPanel {
    static func exportHTML(_ workspaces: [Workspace]) -> String? {
        let name = workspaces.count == 1 ? workspaces[0].name : tr("Markway 書籤", "Markway Bookmarks")
        return save(name: "\(name).html", type: .html) {
            try Data(BookmarkExporter.html(for: workspaces).utf8).write(to: $0, options: .atomic)
            return tr("已匯出 \(BookmarkExporter.linkCount(in: workspaces)) 個連結。", "Exported " + plural(BookmarkExporter.linkCount(in: workspaces), "link") + ".")
        }
    }

    static func saveBackup(of model: AppModel) -> String? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return save(name: tr("Markway 備份 \(formatter.string(from: Date())).json", "Markway Backup \(formatter.string(from: Date())).json"), type: .json) {
            try model.makeBackup().encoded().write(to: $0, options: .atomic)
            return tr("已備份 \(model.workspaces.count) 個工作區。", "Backed up " + plural(model.workspaces.count, "workspace") + ".")
        }
    }

    static func restoreBackup(into model: AppModel) -> String? {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.message = tr("選擇 Markway 的備份檔", "Choose a Markway backup")
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        do {
            let backup = try Backup.read(Data(contentsOf: url))
            let links = BookmarkExporter.linkCount(in: backup.state.workspacesAndShared)
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = tr("要用備份取代目前的書籤嗎？", "Replace your bookmarks with this backup?")
            alert.informativeText = tr("備份裡有 \(backup.state.workspaces.count) 個工作區、\(links) 個連結。目前的內容會先另存一份到資料夾裡的 Backups，再被取代。", "The backup has " + plural(backup.state.workspaces.count, "workspace") + " and " + plural(links, "link") + ". What you have now is saved to the Backups folder first, then replaced.")
            alert.addButton(withTitle: tr("還原", "Restore"))
            alert.addButton(withTitle: tr("取消", "Cancel"))
            guard alert.runModal() == .alertFirstButtonReturn else { return nil }
            try model.restore(backup)
            return tr("已還原 \(backup.state.workspaces.count) 個工作區、\(links) 個連結。", "Restored " + plural(backup.state.workspaces.count, "workspace") + " and " + plural(links, "link") + ".")
        } catch {
            return tr("無法還原：\(error.localizedDescription)", "Could not restore: \(error.localizedDescription)")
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
            return tr("無法儲存：\(error.localizedDescription)", "Could not save: \(error.localizedDescription)")
        }
    }
}
