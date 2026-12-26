import AppKit

/// The page to offer when saving from another app.
struct BrowserPage: Equatable {
    var url = ""
    var title = ""
    /// The browser it is open in.
    var browserId: String?
    /// Something to tell the user, such as a missing permission.
    var notice: String?

    /// Asks the browser in front for its current page. Uses a copied address if that is not possible.
    @MainActor
    static func current() -> BrowserPage {
        let copied = NSPasteboard.general.string(forType: .string)
        guard let app = NSWorkspace.shared.frontmostApplication, let id = app.bundleIdentifier, id != Bundle.main.bundleIdentifier,
              BrowserManager.installedBrowsers().contains(where: { $0.bundleId == id }) else { return fromCopied(copied) }
        let name = app.localizedName ?? "瀏覽器"
        guard let script = script(forBrowser: id) else {
            return fromCopied(copied, browserId: id, notice: "\(name) 不提供目前的網址。請先複製網址，再按一次快捷鍵。")
        }
        var error: NSDictionary?
        let result = NSAppleScript(source: script)?.executeAndReturnError(&error)
        if let url = result?.atIndex(1)?.stringValue, isWebAddress(url) {
            return BrowserPage(url: url, title: result?.atIndex(2)?.stringValue ?? "", browserId: id)
        }
        // -1743: the user has not allowed it.
        let denied = error?[NSAppleScript.errorNumber] as? Int == -1743
        return fromCopied(copied, browserId: id, notice: denied
            ? "沒有讀取 \(name) 網址的權限。請到「系統設定」→「隱私權與安全性」→「自動化」，允許 Markway 控制 \(name)。"
            : "讀不到 \(name) 目前的網頁，請自行貼上網址。")
    }

    /// Firefox has no way to ask, so it gives `nil`.
    static func script(forBrowser id: String) -> String? {
        let lower = id.lowercased()
        // Goes into the script, so only what bundle identifiers can contain.
        guard id.range(of: "^[A-Za-z0-9.-]+$", options: .regularExpression) != nil else { return nil }
        if lower.hasPrefix("org.mozilla.") { return nil }
        let isSafari = lower.hasPrefix("com.apple.safari")
        let tab = isSafari ? "current tab of front window" : "active tab of front window"
        return "tell application id \"\(id)\" to return {URL of \(tab), \(isSafari ? "name" : "title") of \(tab)}"
    }

    static func fromCopied(_ text: String?, browserId: String? = nil, notice: String? = nil) -> BrowserPage {
        let text = text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard isWebAddress(text) else { return BrowserPage(browserId: browserId, notice: notice) }
        return BrowserPage(url: text, browserId: browserId, notice: notice.map { _ in "已填入剪貼簿裡的網址，請確認是不是這一頁。" })
    }

    static func isWebAddress(_ text: String) -> Bool {
        guard text.rangeOfCharacter(from: .whitespacesAndNewlines) == nil, let url = URL(string: text), url.host != nil else { return false }
        return ["http", "https"].contains(url.scheme?.lowercased() ?? "")
    }

    /// The workspace that uses the page's browser, preferring the active one.
    static func suggestedWorkspace(browserId: String?, active: Workspace, in workspaces: [Workspace],
                                   browserOf: (Workspace) -> String?) -> UUID {
        guard let browserId, browserOf(active) != browserId else { return active.id }
        // Only one that was given this browser, not one that follows the default.
        return workspaces.first { $0.browserBundleId == browserId }?.id ?? active.id
    }
}
