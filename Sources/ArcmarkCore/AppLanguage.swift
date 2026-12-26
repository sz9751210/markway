import Foundation

/// The interface is in Traditional Chinese or English, following the language chosen in System Settings.
enum AppLanguage {
    static let isChinese = isChinese(ProcessInfo.processInfo.environment["MARKWAY_LANGUAGE"].map { [$0] } ?? Locale.preferredLanguages)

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
