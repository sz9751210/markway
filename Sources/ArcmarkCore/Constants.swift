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
    var rowHeight: CGFloat = 40
    var verticalGap: CGFloat = 2
    let overscrollBottom: CGFloat = 80
    let leftPadding: CGFloat = 12
    var iconSize: CGFloat = 18
    /// The square behind an icon.
    var iconTileSize: CGFloat = 28
    var titleGap: CGFloat = 15
    let indentWidth: CGFloat = 20
    var rowCornerRadius: CGFloat = 8
    var iconCornerRadius: CGFloat = 4
    var linkTitleFont: NSFont = NSFont.systemFont(ofSize: 13.5, weight: .regular)
    var folderTitleFont: NSFont = NSFont.systemFont(ofSize: 13.5, weight: .semibold)
    /// Drawn as an icon with the title below it.
    var isTile = false

    static var compact: ListMetrics {
        ListMetrics(rowHeight: 27, verticalGap: 1, iconSize: 15, iconTileSize: 21, titleGap: 11, rowCornerRadius: 6, iconCornerRadius: 3,
                    linkTitleFont: .systemFont(ofSize: 13), folderTitleFont: .systemFont(ofSize: 13, weight: .semibold))
    }

    static var tile: ListMetrics {
        ListMetrics(iconSize: 28, iconTileSize: 48, rowCornerRadius: 10, iconCornerRadius: 6, linkTitleFont: .systemFont(ofSize: 12), isTile: true)
    }

    var titleColor: NSColor { Palette.ink.withAlphaComponent(0.92) }
    var hoverBackgroundColor: NSColor { Palette.hover }
    var selectedBackgroundColor: NSColor { Palette.selection }
    var deleteTintColor: NSColor { Palette.ink.withAlphaComponent(0.5) }
    var iconTintColor: NSColor { Palette.ink.withAlphaComponent(0.65) }
}
