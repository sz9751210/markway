import AppKit

/// A menu item that runs a closure.
final class ActionMenuItem: NSMenuItem {
    private let handler: () -> Void

    init(title: String, isOn: Bool = false, handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(run), keyEquivalent: "")
        target = self
        state = isOn ? .on : .off
    }

    required init(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func run() {
        handler()
    }
}

/// Menus that list installed browsers, each with its profiles.
@MainActor
enum BrowserMenu {
    /// Chooses the browser and profile a workspace opens its links with. `nil` means the app default.
    static func forWorkspace(_ workspace: Workspace, onSelect: @escaping (BrowserTarget?) -> Void) -> NSMenu {
        let current = workspace.browserBundleId.map {
            BrowserTarget(bundleId: $0, profile: workspace.browserProfiles[$0])
        }
        let menu = targets(current: current) { onSelect($0) }
        let followsDefault = ActionMenuItem(title: tr("預設瀏覽器", "Default browser"), isOn: current == nil) { onSelect(nil) }
        menu.insertItem(followsDefault, at: 0)
        menu.insertItem(.separator(), at: 1)
        return menu
    }

    static func targets(current: BrowserTarget? = nil, onSelect: @escaping (BrowserTarget) -> Void) -> NSMenu {
        let menu = NSMenu()
        for browser in BrowserManager.installedBrowsers() {
            let isCurrentBrowser = current?.bundleId == browser.bundleId
            let profiles = BrowserManager.detectProfiles(bundleId: browser.bundleId)
            let item: NSMenuItem
            if profiles.isEmpty {
                let target = BrowserTarget(bundleId: browser.bundleId, profile: nil)
                item = ActionMenuItem(title: browser.name, isOn: isCurrentBrowser) { onSelect(target) }
            } else {
                item = NSMenuItem(title: browser.name, action: nil, keyEquivalent: "")
                item.state = isCurrentBrowser ? .on : .off
                let submenu = NSMenu()
                let lastUsed = BrowserTarget(bundleId: browser.bundleId, profile: nil)
                submenu.addItem(ActionMenuItem(title: tr("上次使用的設定檔", "Last used profile"), isOn: current == lastUsed) { onSelect(lastUsed) })
                submenu.addItem(.separator())
                for profile in profiles {
                    let target = BrowserTarget(bundleId: browser.bundleId, profile: profile.id)
                    submenu.addItem(ActionMenuItem(title: profile.displayName, isOn: current == target) { onSelect(target) })
                }
                item.submenu = submenu
            }
            if let icon = browser.icon?.copy() as? NSImage {
                icon.size = NSSize(width: 16, height: 16)
                item.image = icon
            }
            menu.addItem(item)
        }
        return menu
    }

    /// Lists browser profiles that have bookmarks to import.
    static func importSources(onSelect: @escaping (BrowserTarget, _ title: String, _ directory: URL) -> Void) -> NSMenu {
        let menu = NSMenu()
        for browser in BrowserManager.installedBrowsers() {
            guard let dataDirectory = BrowserManager.chromiumDataDirectory(bundleId: browser.bundleId) else { continue }
            for profile in BrowserManager.detectProfiles(bundleId: browser.bundleId) {
                let directory = dataDirectory.appendingPathComponent(profile.id)
                guard BrowserBookmarkImporter.hasBookmarks(profileDirectory: directory) else { continue }
                let target = BrowserTarget(bundleId: browser.bundleId, profile: profile.id)
                let item = ActionMenuItem(title: "\(browser.name) – \(profile.displayName)") {
                    onSelect(target, "\(browser.name) \(profile.displayName)", directory)
                }
                if let icon = browser.icon?.copy() as? NSImage {
                    icon.size = NSSize(width: 16, height: 16)
                    item.image = icon
                }
                menu.addItem(item)
            }
        }
        if menu.items.isEmpty {
            menu.addItem(NSMenuItem(title: tr("找不到瀏覽器書籤", "No browser bookmarks found"), action: nil, keyEquivalent: ""))
        }
        return menu
    }
}
