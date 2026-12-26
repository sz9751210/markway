import AppKit
import ArcmarkCore

@MainActor
@main
struct ArcmarkApp {
    private static var appDelegate: AppDelegate?

    static func main() {
        autoreleasepool {
            let app = NSApplication.shared
            let delegate = AppDelegate()
            delegate.makeUpdater = { SparkleUpdater.makeIfConfigured() }
            appDelegate = delegate
            app.delegate = delegate
            app.setActivationPolicy(.regular)
            app.run()
        }
    }
}
