import AppKit
import Foundation

extension Notification.Name {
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
    static let defaultWindowSize = NSSize(width: 900, height: 700)
    /// From this width, tags are listed beside the bookmarks instead of above them.
    static let wideLayoutWidth: CGFloat = 640
    static let settingsMaxWidth: CGFloat = 560
}

struct ListMetrics {
    let rowHeight: CGFloat = 40
    let verticalGap: CGFloat = 4
    let overscrollBottom: CGFloat = 150
    let leftPadding: CGFloat = 8
    let iconSize: CGFloat = 20
    let indentWidth: CGFloat = 16
    let rowCornerRadius: CGFloat = 12
    let iconCornerRadius: CGFloat = 4
    let linkTitleFont: NSFont = NSFont.systemFont(ofSize: 14, weight: .regular)
    let folderTitleFont: NSFont = NSFont.systemFont(ofSize: 14, weight: .semibold)
    let titleColor: NSColor = NSColor.black.withAlphaComponent(0.8)
    let hoverBackgroundColor: NSColor = NSColor.black.withAlphaComponent(0.1)
    let selectedBackgroundColor: NSColor = NSColor.black.withAlphaComponent(0.2)
    let deleteTintColor: NSColor = NSColor.black.withAlphaComponent(0.5)
    let iconTintColor: NSColor = NSColor.black.withAlphaComponent(0.7)
}
