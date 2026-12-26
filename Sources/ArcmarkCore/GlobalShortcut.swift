import Carbon.HIToolbox
import Foundation

/// The shortcuts that work in every app. Raw values identify them to the system.
enum GlobalShortcut: UInt32, CaseIterable {
    case toggleWindow = 1
    case search = 2
    case capture = 3

    private var defaultsKey: String {
        switch self {
        case .toggleWindow: return UserDefaultsKeys.toggleSidebarShortcut
        case .search: return UserDefaultsKeys.searchShortcut
        case .capture: return UserDefaultsKeys.captureShortcut
        }
    }

    private var standard: KeyboardShortcut {
        switch self {
        case .toggleWindow: return .defaultToggleSidebar
        case .search: return KeyboardShortcut(keyCode: UInt32(kVK_ANSI_B), modifierFlags: UInt32(cmdKey | controlKey))
        case .capture: return KeyboardShortcut(keyCode: UInt32(kVK_ANSI_B), modifierFlags: UInt32(cmdKey | controlKey | shiftKey))
        }
    }

    /// `nil` once the user has cleared it.
    var current: KeyboardShortcut? {
        guard let data = UserDefaults.standard.data(forKey: defaultsKey) else { return standard }
        return try? JSONDecoder().decode(KeyboardShortcut.self, from: data)
    }

    func save(_ shortcut: KeyboardShortcut?) {
        // Empty data means "cleared", as opposed to never set.
        let data = shortcut.flatMap { try? JSONEncoder().encode($0) } ?? Data()
        UserDefaults.standard.set(data, forKey: defaultsKey)
        NotificationCenter.default.post(name: .toggleSidebarShortcutChanged, object: nil)
    }
}
