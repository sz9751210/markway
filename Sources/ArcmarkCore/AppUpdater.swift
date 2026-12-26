/// Lets the app target supply its updater, so this library does not depend on the update framework.
@MainActor
public protocol AppUpdater: AnyObject {
    func checkForUpdates()
}
