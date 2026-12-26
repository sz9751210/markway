import AppKit

enum WorkspaceColorId: String, Codable {
    case ember
    case ruby
    case coral
    case tangerine
    case moss
    case ocean
    case indigo
    case graphite
    case settingsBackground

    var name: String {
        switch self {
        case .ember: return tr("粉紅", "Pink")
        case .ruby: return tr("杏橘", "Apricot")
        case .coral: return tr("奶油黃", "Butter")
        case .tangerine: return tr("嫩綠", "Leaf")
        case .moss: return tr("薄荷綠", "Mint")
        case .ocean: return tr("天空藍", "Sky")
        case .indigo: return tr("長春花藍", "Periwinkle")
        case .graphite: return tr("薰衣草紫", "Lavender")
        case .settingsBackground: return tr("設定", "Settings")
        }
    }

    /// English name accepted by the local API; unlike `name`, it must not be translated.
    var apiName: String {
        switch self {
        case .ember: return "Blush"
        case .ruby: return "Apricot"
        case .coral: return "Butter"
        case .tangerine: return "Leaf"
        case .moss: return "Mint"
        case .ocean: return "Sky"
        case .indigo: return "Periwinkle"
        case .graphite: return "Lavender"
        case .settingsBackground: return "Settings"
        }
    }

    var color: NSColor {
        switch self {
        case .ember: return Palette.rgb(0xEE6C8A)
        case .ruby: return Palette.rgb(0xF0913F)
        case .coral: return Palette.rgb(0xE3B52C)
        case .tangerine: return Palette.rgb(0x84BD43)
        case .moss: return Palette.rgb(0x2EB48A)
        case .ocean: return Palette.rgb(0x2F9DE0)
        case .indigo: return Palette.rgb(0x6B7BEF)
        case .graphite: return Palette.rgb(0xA071E6)
        case .settingsBackground: return ThemeConstants.Colors.settingsBackground
        }
    }

    /// The window around the content.
    var windowColor: NSColor {
        self == .settingsBackground ? color : Palette.window(tint: color)
    }

    var textColor: NSColor {
        NSColor.white
    }
}

extension WorkspaceColorId {
    static var allCases: [WorkspaceColorId] {
        [.ember, .ruby, .coral, .tangerine, .moss, .ocean, .indigo, .graphite]
    }

    static func defaultColor() -> WorkspaceColorId { .ember }

    static func randomColor() -> WorkspaceColorId {
        WorkspaceColorId.allCases.randomElement() ?? .defaultColor()
    }
}
