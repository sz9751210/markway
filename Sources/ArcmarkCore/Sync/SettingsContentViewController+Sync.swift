import AppKit

extension SettingsContentViewController {
    @objc func syncNow() { sync?.syncNow() }

    @objc func startSync() {
        guard let sync, let appModel else { return }
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.directoryURL = SyncService.iCloudDrive
        panel.prompt = tr("選擇", "Choose")
        panel.message = tr("選擇兩台 Mac 都能存取的資料夾，例如 iCloud 雲碟。Markway 會在裡面建立「Markway」資料夾。",
                           "Choose a folder that both Macs can use, such as iCloud Drive. Markway creates a “Markway” folder in it.")
        guard panel.runModal() == .OK, let folder = panel.url,
              let excluded = SyncWorkspacesDialog.run(workspaces: SyncWorkspacesDialog.choices(appModel, sync), excluded: [], isStarting: true) else { return }
        do {
            try sync.start(in: folder, excluding: excluded)
        } catch {
            let alert = NSAlert()
            alert.messageText = tr("無法開始同步", "Could not start syncing")
            alert.informativeText = SyncService.text(for: error as? SyncService.Problem ?? .cannotWrite)
            alert.runModal()
        }
        updateSyncStatus()
    }

    @objc func chooseSyncedWorkspaces() {
        guard let sync, let appModel,
              let excluded = SyncWorkspacesDialog.run(workspaces: SyncWorkspacesDialog.choices(appModel, sync), excluded: sync.excluded.union(sync.ignoredWorkspaces.keys), isStarting: false) else { return }
        sync.setExcluded(excluded)
    }

    @objc func stopSync() {
        let alert = NSAlert()
        alert.messageText = tr("要停止同步這台 Mac 嗎？", "Stop syncing this Mac?")
        alert.informativeText = tr("這台 Mac 和其他 Mac 上的書籤都會保留，之後的修改不再互相同步。",
                                   "The bookmarks stay on this Mac and on the others. Later changes are no longer shared.")
        alert.addButton(withTitle: tr("停止同步", "Stop Syncing"))
        alert.addButton(withTitle: tr("取消", "Cancel"))
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        sync?.stop()
    }

    static func syncText(_ sync: SyncService?) -> String {
        guard let sync, sync.isOn else {
            return tr("透過 iCloud 雲碟或其他同步資料夾，讓每台 Mac 有相同的書籤、標籤和筆記。瀏覽器、快捷鍵和提醒由每台 Mac 各自設定。",
                      "Keeps bookmarks, tags and notes the same on every Mac through iCloud Drive or another synced folder. Browsers, shortcuts and reminders are set on each Mac.")
        }
        let place = sync.folder.map { "\n" + tr("資料夾：", "Folder: ") + Self.place(of: $0) } ?? ""
        switch sync.status {
        case .off, .syncing: return tr("同步中…", "Syncing…") + place
        case .waiting: return tr("正在等待其他 Mac 的資料下載…", "Waiting for data from other Macs to download…") + place
        case .failed(let message): return "⚠️ " + message + place
        case .synced(let date, let macs):
            let formatter = DateFormatter()
            formatter.locale = AppLanguage.locale
            formatter.dateStyle = .none
            formatter.timeStyle = .short
            let time = formatter.string(from: date)
            let others = sync.otherMacs.joined(separator: tr("、", ", "))
            return (macs == 1 ? tr("已同步 · \(time) · 還沒有其他 Mac 加入", "Synced at \(time) · No other Mac has joined yet")
                              : tr("已同步 · \(time) · 其他 Mac：\(others)", "Synced at \(time) · Other Macs: \(others)")) + place
        }
    }

    private static func place(of folder: URL) -> String {
        guard let drive = SyncService.iCloudDrive, folder.path.hasPrefix(drive.path) else { return (folder.path as NSString).abbreviatingWithTildeInPath }
        return tr("iCloud 雲碟", "iCloud Drive") + folder.path.dropFirst(drive.path.count)
    }
}

/// Asks which workspaces are synced.
@MainActor
enum SyncWorkspacesDialog {
    struct Choice: Equatable {
        let id: UUID
        let name: String
    }

    /// The workspaces here, then those only on other Macs that were left out here.
    static func choices(_ model: AppModel, _ sync: SyncService) -> [Choice] {
        let names = Set(model.workspaces.map { SyncDocument.comparable($0.name) })
        return model.workspaces.map { Choice(id: $0.id, name: $0.name) }
            + sync.ignoredWorkspaces.filter { id, name in !model.workspaces.contains { $0.id == id } && !names.contains(SyncDocument.comparable(name)) }
                .map { Choice(id: $0.key, name: $0.value) }.sorted { $0.name < $1.name }
    }

    static func makeList(_ choices: [Choice], excluded: Set<UUID>) -> (view: NSView, boxes: [NSButton]) {
        let boxes = choices.map { choice -> NSButton in
            let box = NSButton(checkboxWithTitle: choice.name, target: nil, action: nil)
            box.state = excluded.contains(choice.id) ? .off : .on
            box.lineBreakMode = .byTruncatingTail
            return box
        }
        let rowHeight = 24.0, width = 280.0
        let list = FlippedContentView(frame: NSRect(x: 0, y: 0, width: width, height: rowHeight * Double(boxes.count)))
        for (index, box) in boxes.enumerated() {
            box.frame = NSRect(x: 2, y: rowHeight * Double(index), width: width - 20, height: rowHeight)
            list.addSubview(box)
        }
        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: width, height: min(list.frame.height, rowHeight * 8)))
        scroll.documentView = list
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false
        return (scroll, boxes)
    }

    /// Returns the workspaces to leave out, or `nil` when cancelled.
    static func run(workspaces: [Choice], excluded: Set<UUID>, isStarting: Bool) -> Set<UUID>? {
        let alert = NSAlert()
        alert.messageText = tr("要同步哪些工作區？", "Which workspaces should sync?")
        alert.informativeText = isStarting
            ? tr("沒有勾選的工作區只留在這台 Mac，不會放進同步資料夾。名稱相同的工作區會合併。「共用」一定會同步。",
                 "Workspaces that are not checked stay on this Mac and are not put in the synced folder. Workspaces with the same name are combined. Shared bookmarks always sync.")
            : tr("取消勾選後，這台 Mac 會保留該工作區，但不再同步。其他 Mac 上已有的內容不會刪除。",
                 "A workspace you uncheck stays on this Mac but no longer syncs. Copies on other Macs are not deleted.")
        let (view, boxes) = makeList(workspaces, excluded: excluded)
        alert.accessoryView = view
        alert.addButton(withTitle: isStarting ? tr("開始同步", "Start Syncing") : tr("儲存", "Save"))
        alert.addButton(withTitle: tr("取消", "Cancel"))
        guard alert.runModal() == .alertFirstButtonReturn else { return nil }
        return Set(zip(workspaces, boxes).filter { $1.state == .off }.map(\.0.id))
    }
}
