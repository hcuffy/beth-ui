import AppKit
import BethCore

@MainActor
enum AppRelaunch {
    static var shutdown: (@MainActor () async -> Void)?

    static func perform() {
        Task {
            if let shutdown { await ServerShutdown().run(shutdown) }
            RunMarker().finish()
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.createsNewApplicationInstance = true
            do {
                _ = try await NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration)
                exit(0)
            } catch {
                RunMarker().start()
                reportFailure()
            }
        }
    }

    private static func reportFailure() {
        let alert = NSAlert()
        alert.messageText = "Beth was updated but could not open again."
        alert.informativeText =
            "Quit Beth, then open it from the Applications folder. The previous version is in ~/Library/Application Support/Beth/updates/previous."
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }
}
