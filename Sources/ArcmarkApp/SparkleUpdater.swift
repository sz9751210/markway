import ArcmarkCore
import Foundation
import Sparkle

/// Updates the app from GitHub releases. Sparkle verifies each download against `SUPublicEDKey`.
@MainActor
final class SparkleUpdater: AppUpdater {
    private let controller = SPUStandardUpdaterController(
        startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil
    )

    /// `nil` when the app was built without a signing key, since no update could be trusted.
    static func makeIfConfigured() -> SparkleUpdater? {
        guard let key = Bundle.main.object(forInfoDictionaryKey: "SUPublicEDKey") as? String, !key.isEmpty else {
            return nil
        }
        return SparkleUpdater()
    }

    func checkForUpdates() {
        controller.checkForUpdates(nil)
    }
}
