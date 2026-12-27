import Foundation

/// The interface is in Traditional Chinese or English, following the system language unless one is chosen in Settings.
enum AppLanguage {
    enum Choice: String, CaseIterable {
        case system, chinese = "zh-Hant", english = "en"

        /// Languages are written in themselves, so people can find theirs.
        var title: String {
            switch self {
            case .system: return tr("跟隨系統", "Same as System")
            case .chinese: return "繁體中文"
            case .english: return "English"
            }
        }
    }

    /// Only changed on the main thread, when a language is chosen in Settings.
    private(set) static var isChinese =
        isChinese(ProcessInfo.processInfo.environment["MARKWAY_LANGUAGE"].map { [$0] } ?? Locale.preferredLanguages)

    /// Kept where System Settings keeps the language of a single app, so both always show the same choice.
    /// macOS and Sparkle read it when the app starts.
    @MainActor
    static var choice: Choice {
        get {
            guard let own = languages(kCFPreferencesCurrentApplication), !own.isEmpty else { return .system }
            return isChinese(own) ? .chinese : .english
        }
        set {
            let own = newValue == .system ? nil : [newValue.rawValue] as CFArray
            CFPreferencesSetAppValue(key, own, kCFPreferencesCurrentApplication)
            CFPreferencesAppSynchronize(kCFPreferencesCurrentApplication)
            isChinese = isChinese(own as? [String] ?? languages(kCFPreferencesAnyApplication) ?? [])
            NotificationCenter.default.post(name: .languageChanged, object: nil)
        }
    }

    private static let key = "AppleLanguages" as CFString

    private static func languages(_ application: CFString) -> [String]? {
        CFPreferencesCopyValue(key, application, kCFPreferencesCurrentUser, kCFPreferencesAnyHost) as? [String]
    }

    static var locale: Locale { Locale(identifier: isChinese ? "zh_TW" : "en_US") }

    /// Uses the first language the app has. Anyone with neither gets English.
    static func isChinese(_ preferred: [String]) -> Bool {
        for language in preferred.map({ $0.lowercased() }) {
            if language.hasPrefix("zh") || language.hasPrefix("yue") { return true }
            if language.hasPrefix("en") { return false }
        }
        return false
    }
}

/// Every text people see is written in both languages where it is used.
func tr(_ chinese: @autoclosure () -> String, _ english: @autoclosure () -> String) -> String {
    AppLanguage.isChinese ? chinese() : english()
}

/// "1 link", "2 links". Only for the English texts.
func plural(_ count: Int, _ noun: String) -> String {
    "\(count) \(noun)\(count == 1 ? "" : "s")"
}
