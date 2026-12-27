import AppKit
import Foundation

extension Notification.Name {
    static let languageChanged = Notification.Name("languageChanged")
    static let defaultBrowserChanged = Notification.Name("defaultBrowserChanged")
}

enum UserDefaultsKeys {
    static let defaultBrowserBundleId = "defaultBrowserBundleId"
    static let alwaysOnTopEnabled = "alwaysOnTopEnabled"
    static let lastSelectedWorkspaceId = "lastSelectedWorkspaceId"
    static let mainWindowSize = "mainWindowSize"
    static let sidebarAttachmentEnabled = "sidebarAttachmentEnabled"
    static let sidebarPosition = "sidebarPosition"
    static let lastArcImportDate = "lastArcImportDate"
    static let arcImportCount = "arcImportCount"
    static let toggleSidebarShortcut = "toggleSidebarShortcut"
    static let searchShortcut = "searchShortcut"
    static let captureShortcut = "captureShortcut"
    static let collapseFoldersAtLaunch = "collapseFoldersAtLaunch"
    static let tooltipsEnabled = "tooltipsEnabled"
    static let swipeToSwitchEnabled = "swipeToSwitchEnabled"
    static let samplesOffered = "samplesOffered"
    static let largerWindowApplied = "largerWindowApplied"
    static let tutorialDismissed = "tutorialDismissed"
}

let nodePasteboardType = NSPasteboard.PasteboardType("com.arcmark.node")
let workspacePasteboardType = NSPasteboard.PasteboardType("com.arcmark.workspace")

struct TooltipConstants {
    static let showDelay: TimeInterval = 1.2
}

struct LayoutConstants {
    static let windowPadding: CGFloat = 8
    static let cardCornerRadius: CGFloat = 12
    static let defaultWindowSize = NSSize(width: 900, height: 700)
    /// From this width, tags are listed beside the bookmarks instead of above them.
    static let wideLayoutWidth: CGFloat = 640
    static let settingsMaxWidth: CGFloat = 560
}

struct ListMetrics {
    let rowHeight: CGFloat = 40
    let verticalGap: CGFloat = 2
    let overscrollBottom: CGFloat = 80
    let leftPadding: CGFloat = 12
    let iconSize: CGFloat = 18
    let indentWidth: CGFloat = 20
    let rowCornerRadius: CGFloat = 8
    let iconCornerRadius: CGFloat = 4
    let linkTitleFont: NSFont = NSFont.systemFont(ofSize: 13.5, weight: .regular)
    let folderTitleFont: NSFont = NSFont.systemFont(ofSize: 13.5, weight: .semibold)
    var titleColor: NSColor { Palette.ink.withAlphaComponent(0.92) }
    var hoverBackgroundColor: NSColor { Palette.hover }
    var selectedBackgroundColor: NSColor { Palette.selection }
    var deleteTintColor: NSColor { Palette.ink.withAlphaComponent(0.5) }
    var iconTintColor: NSColor { Palette.ink.withAlphaComponent(0.65) }
}
