import AppKit

/// Saves the page open in the browser, from over any app.
@MainActor
final class CapturePanelController {
    private let model: AppModel
    private let onAdded: (UUID, URL) -> Void
    private(set) var panel: NSPanel?
    private(set) var dialog: CaptureDialog?

    /// `onAdded` gets the new bookmark when it has no title of its own yet.
    init(model: AppModel, onAdded: @escaping (UUID, URL) -> Void) {
        self.model = model
        self.onAdded = onAdded
    }

    func toggle() {
        // Asks the browser before this window comes in front.
        panel == nil ? show(BrowserPage.current()) : close()
    }

    func show(_ page: BrowserPage) {
        close()
        let workspaces = model.selectableWorkspaces
        let suggested = BrowserPage.suggestedWorkspace(browserId: page.browserId, active: model.activeWorkspace, in: model.workspaces) {
            BrowserManager.target(for: $0)?.bundleId
        }
        let key = Duplicates.key(page.url)
        let places = page.url.isEmpty ? [] : workspaces.filter { Duplicates.entries(in: $0).contains { Duplicates.key($0.link.url) == key } }
        let notice = places.isEmpty ? page.notice : tr("這個網址已經在「\(places.map(\.name).joined(separator: "」、「"))」裡了。", "This address is already in \(places.map(\.name).joined(separator: ", ")).")
        let dialog = CaptureDialog(page: page, notice: notice, workspaces: workspaces, selected: suggested, known: model.allTags) { [weak self] in
            self?.add($0)
        }
        dialog.onClose = { [weak self] in self?.close() }
        let size = NSSize(width: 520, height: 620)
        let panel = KeyPanel(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .modalPanel
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.contentView = dialog
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        if let area = screen?.visibleFrame {
            panel.setFrameTopLeftPoint(NSPoint(x: area.midX - size.width / 2, y: area.maxY - area.height * 0.1))
        }
        self.panel = panel
        self.dialog = dialog
        panel.makeKeyAndOrderFront(nil)
        dialog.focusFirst()
    }

    func close() {
        guard let old = panel else { return }
        panel = nil
        dialog = nil
        old.orderOut(nil)
    }

    private func add(_ entry: CaptureDialog.Entry) {
        guard let url = URL(string: entry.url) else { return }
        let title = entry.title.isEmpty ? url.host ?? entry.url : entry.title
        guard let id = model.addLink(urlString: entry.url, title: title, workspaceId: entry.workspaceId, parentId: nil, tags: entry.tags) else { return }
        if entry.title.isEmpty { onAdded(id, url) }
    }
}

/// Title, address, workspace and tags of a new bookmark.
final class CaptureDialog: TagDialog {
    struct Entry: Equatable {
        let title: String
        let url: String
        let workspaceId: UUID
        let tags: [String]
    }

    let titleField = NSTextField(string: "")
    let urlField = NSTextField(string: "")
    let workspacePopup = NSPopUpButton()
    private let workspaces: [Workspace]
    private let onAdd: (Entry) -> Void

    init(page: BrowserPage, notice: String?, workspaces: [Workspace], selected: UUID, known: [String], onAdd: @escaping (Entry) -> Void) {
        self.workspaces = workspaces
        self.onAdd = onAdd
        let titleBox = Self.makeBox(titleField, placeholder: tr("名稱（留空會自動取得）", "Title (leave empty to get it from the page)"), isAccented: false)
        let urlBox = Self.makeBox(urlField, placeholder: "https://example.com", isAccented: false)
        titleField.stringValue = page.title
        urlField.stringValue = page.url
        for workspace in workspaces {
            let item = NSMenuItem(title: workspace.name, action: nil, keyEquivalent: "")
            item.image = NSImage(size: NSSize(width: 10, height: 10), flipped: false) { rect in
                workspace.colorId.color.setFill()
                NSBezierPath(ovalIn: rect).fill()
                return true
            }
            workspacePopup.menu?.addItem(item)
        }
        workspacePopup.selectItem(at: workspaces.firstIndex { $0.id == selected } ?? 0)
        workspacePopup.setAccessibilityLabel(tr("存到哪個工作區", "Workspace to save to"))
        let label = NSTextField(labelWithString: tr("存到", "Save to"))
        label.font = .systemFont(ofSize: 13)
        label.textColor = Palette.secondaryText
        let row = NSStackView(views: [label, workspacePopup])
        super.init(title: tr("收藏網頁", "Save Page"), message: notice, tags: [], known: known, above: [titleBox, urlBox, row], isOverlay: false, onSave: { _ in })
        titleField.delegate = self
        urlField.delegate = self
        titleField.nextKeyView = urlField
        urlField.nextKeyView = field
        field.nextKeyView = titleField
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// The tags are what is left to fill in, unless the address is missing.
    func focusFirst() {
        window?.makeFirstResponder(urlField.stringValue.isEmpty ? urlField : field)
    }

    override func save() {
        let url = urlField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard BrowserPage.isWebAddress(url), workspaces.indices.contains(workspacePopup.indexOfSelectedItem) else {
            NSSound.beep()
            window?.makeFirstResponder(urlField)
            return
        }
        let entry = Entry(title: titleField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines), url: url,
                          workspaceId: workspaces[workspacePopup.indexOfSelectedItem].id, tags: takeTags())
        close()
        onAdd(entry)
    }
}
