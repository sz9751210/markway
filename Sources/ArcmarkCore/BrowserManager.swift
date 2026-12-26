import AppKit
import SQLite3

struct BrowserInfo: Equatable {
    let bundleId: String
    let name: String
    let icon: NSImage?
}

struct BrowserProfile {
    let id: String          // Internal identifier (directory name for Chrome, relative path for Firefox selectable profiles, profile name for Firefox legacy)
    let displayName: String // Human-readable name
}

struct BrowserTarget: Equatable {
    let bundleId: String
    let profile: String?
}

enum BrowserManager {
    static func installedBrowsers() -> [BrowserInfo] {
        guard let probeURL = URL(string: "http://example.com") else { return [] }
        let urls = NSWorkspace.shared.urlsForApplications(toOpen: probeURL)
        var seen: Set<String> = []
        return urls.compactMap { url in
            guard let bundle = Bundle(url: url) else { return nil }
            guard let bundleId = bundle.bundleIdentifier else { return nil }
            if seen.contains(bundleId) { return nil }
            seen.insert(bundleId)
            let name = bundle.object(forInfoDictionaryKey: "CFBundleName") as? String ?? bundleId
            let icon = NSWorkspace.shared.icon(forFile: url.path)
            return BrowserInfo(bundleId: bundleId, name: name, icon: icon)
        }
        .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    static func defaultBrowserBundleId() -> String? {
        guard let probeURL = URL(string: "http://example.com") else { return nil }
        guard let appURL = NSWorkspace.shared.urlForApplication(toOpen: probeURL) else { return nil }
        return Bundle(url: appURL)?.bundleIdentifier
    }

    static func resolveDefaultBrowserBundleId() -> String? {
        if let stored = UserDefaults.standard.string(forKey: UserDefaultsKeys.defaultBrowserBundleId) {
            return stored
        }
        return defaultBrowserBundleId()
    }

    /// The browser and profile that should open a workspace's links.
    /// Falls back to the default browser if the chosen one has been uninstalled.
    static func target(for workspace: Workspace) -> BrowserTarget? {
        if let chosen = workspace.browserBundleId,
           NSWorkspace.shared.urlForApplication(withBundleIdentifier: chosen) != nil {
            return BrowserTarget(bundleId: chosen, profile: workspace.browserProfiles[chosen])
        }
        guard let bundleId = resolveDefaultBrowserBundleId() else { return nil }
        return BrowserTarget(bundleId: bundleId, profile: workspace.browserProfiles[bundleId])
    }

    /// Opens in the default browser.
    static func open(url: URL) {
        open(url: url, in: resolveDefaultBrowserBundleId().map { BrowserTarget(bundleId: $0, profile: nil) })
    }

    static func open(url: URL, in target: BrowserTarget?) {
        guard let target,
              let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: target.bundleId) else {
            NSWorkspace.shared.open(url)
            return
        }

        // With a profile: run the browser binary directly, which also works when it is already running.
        if let profile = target.profile, !profile.isEmpty,
           let executablePath = Bundle(url: appURL)?.executablePath {
            let args = profileArguments(for: target.bundleId, profile: profile)
            if !args.isEmpty {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: executablePath)
                process.arguments = args + [url.absoluteString]
                process.standardOutput = FileHandle.nullDevice
                process.standardError = FileHandle.nullDevice
                if (try? process.run()) != nil { return }
            }
        }

        NSWorkspace.shared.open([url], withApplicationAt: appURL, configuration: .init(), completionHandler: nil)
    }

    /// Short label such as "Edge (Work)".
    static func displayName(for target: BrowserTarget) -> String {
        let name = NSWorkspace.shared.urlForApplication(withBundleIdentifier: target.bundleId)
            .map { FileManager.default.displayName(atPath: $0.path).replacingOccurrences(of: ".app", with: "") }
            .map { $0.replacingOccurrences(of: "Microsoft ", with: "").replacingOccurrences(of: "Google ", with: "") }
            ?? target.bundleId
        guard let profile = target.profile else { return name }
        let profileName = detectProfiles(bundleId: target.bundleId).first { $0.id == profile }?.displayName ?? profile
        return "\(name) (\(profileName))"
    }

    static func isRunning(bundleId: String) -> Bool {
        return NSWorkspace.shared.runningApplications.contains { $0.bundleIdentifier == bundleId }
    }

    static func frontmostApp() -> NSRunningApplication? {
        return NSWorkspace.shared.frontmostApplication
    }

    // MARK: - Browser Profile Support

    /// Chromium browsers and their folder in ~/Library/Application Support.
    private static let chromiumSupportDirs: [String: String] = [
        "com.google.chrome": "Google/Chrome",
        "com.google.chrome.canary": "Google/Chrome Canary",
        "com.microsoft.edgemac": "Microsoft Edge",
        "com.vivaldi.vivaldi": "Vivaldi",
        "com.brave.browser": "BraveSoftware/Brave-Browser",
        "org.chromium.chromium": "Chromium",
        "net.imput.helium": "net.imput.helium"
    ]

    private static let firefoxBundleIds: Set<String> = [
        "org.mozilla.firefox", "org.mozilla.firefoxdeveloperedition"
    ]

    /// Data folder of a Chromium browser, or `nil` for other browsers.
    static func chromiumDataDirectory(bundleId: String) -> URL? {
        chromiumSupportDirs[bundleId.lowercased()].map {
            FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/Application Support/\($0)")
        }
    }

    static func supportsProfiles(bundleId: String) -> Bool {
        chromiumSupportDirs[bundleId.lowercased()] != nil || firefoxBundleIds.contains(bundleId.lowercased())
    }

    static func detectProfiles(bundleId: String) -> [BrowserProfile] {
        if let dir = chromiumDataDirectory(bundleId: bundleId) {
            return detectChromiumProfiles(dataDirectory: dir)
        }
        if firefoxBundleIds.contains(bundleId.lowercased()) {
            return detectFirefoxProfiles(supportDir: "Firefox")
        }
        return []
    }

    static func profileArguments(for bundleId: String, profile: String) -> [String] {
        if chromiumSupportDirs[bundleId.lowercased()] != nil {
            return ["--profile-directory=\(profile)"]
        }
        guard firefoxBundleIds.contains(bundleId.lowercased()) else { return [] }
        // Selectable Profiles: profile is a relative path like "Profiles/xxxx.Name"
        if profile.hasPrefix("Profiles/") {
            let absolutePath = FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/Application Support/Firefox")
                .appendingPathComponent(profile)
                .path
            return ["-profile", absolutePath]
        }
        // Legacy: profile is a name from profiles.ini
        return ["-P", profile]
    }

    // MARK: - Private Profile Detection

    static func detectChromiumProfiles(dataDirectory: URL) -> [BrowserProfile] {
        let localStatePath = dataDirectory.appendingPathComponent("Local State")

        guard let data = try? Data(contentsOf: localStatePath),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let profileSection = json["profile"] as? [String: Any],
              let infoCache = profileSection["info_cache"] as? [String: Any] else {
            return []
        }

        var profiles: [BrowserProfile] = []
        for (dirName, value) in infoCache {
            if let profileInfo = value as? [String: Any],
               let name = profileInfo["name"] as? String {
                profiles.append(BrowserProfile(id: dirName, displayName: name))
            }
        }

        return profiles.sorted { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }
    }

    private static func detectFirefoxProfiles(supportDir: String) -> [BrowserProfile] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let firefoxDir = home.appendingPathComponent("Library/Application Support/\(supportDir)")

        // Try new Selectable Profiles system first (Firefox 128+)
        let selectableProfiles = detectFirefoxSelectableProfiles(firefoxDir: firefoxDir)
        if !selectableProfiles.isEmpty {
            return selectableProfiles
        }

        // Fallback: parse profiles.ini names (legacy Firefox)
        return detectFirefoxLegacyProfiles(firefoxDir: firefoxDir)
    }

    /// Reads Firefox Selectable Profiles from Profile Groups SQLite databases.
    /// These databases are linked via the StoreID field in profiles.ini.
    private static func detectFirefoxSelectableProfiles(firefoxDir: URL) -> [BrowserProfile] {
        let profilesIniPath = firefoxDir.appendingPathComponent("profiles.ini")

        guard let contents = try? String(contentsOf: profilesIniPath, encoding: .utf8) else {
            return []
        }

        // Parse profiles.ini to find StoreID values
        var storeIds: Set<String> = []
        for line in contents.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.lowercased().hasPrefix("storeid=") {
                let value = String(trimmed.dropFirst(8))
                if !value.isEmpty {
                    storeIds.insert(value)
                }
            }
        }

        if storeIds.isEmpty {
            return []
        }

        // Read profiles from each Profile Groups SQLite database
        let profileGroupsDir = firefoxDir.appendingPathComponent("Profile Groups")
        var profiles: [BrowserProfile] = []
        var seenPaths: Set<String> = []

        for storeId in storeIds {
            let dbPath = profileGroupsDir.appendingPathComponent("\(storeId).sqlite").path
            for profile in readFirefoxProfileGroupDB(dbPath: dbPath) {
                if !seenPaths.contains(profile.id) {
                    seenPaths.insert(profile.id)
                    profiles.append(profile)
                }
            }
        }

        return profiles.sorted { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }
    }

    /// Reads the Profiles table from a Firefox Profile Groups SQLite database.
    /// Returns profiles with id = relative path (e.g. "Profiles/xxxx.Name") and displayName = human-readable name.
    private static func readFirefoxProfileGroupDB(dbPath: String) -> [BrowserProfile] {
        var db: OpaquePointer?
        guard sqlite3_open_v2(dbPath, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else {
            return []
        }
        defer { sqlite3_close(db) }

        var stmt: OpaquePointer?
        let query = "SELECT path, name FROM Profiles ORDER BY id"
        guard sqlite3_prepare_v2(db, query, -1, &stmt, nil) == SQLITE_OK else {
            return []
        }
        defer { sqlite3_finalize(stmt) }

        var profiles: [BrowserProfile] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            guard let pathCStr = sqlite3_column_text(stmt, 0),
                  let nameCStr = sqlite3_column_text(stmt, 1) else {
                continue
            }
            let path = String(cString: pathCStr)
            let name = String(cString: nameCStr)
            profiles.append(BrowserProfile(id: path, displayName: name))
        }

        return profiles
    }

    /// Fallback for older Firefox versions without Selectable Profiles.
    /// Parses profiles.ini Name fields and uses them as both id and displayName.
    private static func detectFirefoxLegacyProfiles(firefoxDir: URL) -> [BrowserProfile] {
        let profilesIniPath = firefoxDir.appendingPathComponent("profiles.ini")

        guard let contents = try? String(contentsOf: profilesIniPath, encoding: .utf8) else {
            return []
        }

        var profiles: [BrowserProfile] = []
        var currentName: String?

        for line in contents.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("[Profile") || trimmed.hasPrefix("[Install") {
                if let name = currentName {
                    profiles.append(BrowserProfile(id: name, displayName: name))
                }
                currentName = nil
            }
            if trimmed.lowercased().hasPrefix("name=") {
                let value = String(trimmed.dropFirst(5))
                currentName = value
            }
        }

        // Don't forget the last profile section
        if let name = currentName {
            profiles.append(BrowserProfile(id: name, displayName: name))
        }

        return profiles.sorted { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }
    }
}
