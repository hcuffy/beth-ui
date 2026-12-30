import AppKit
import BethCore

@MainActor
enum AppRelaunch {
    struct Failure {
        var title: String
        var text: String

        static let afterUpdate = Failure(
            title: "Beth was updated but could not open again.",
            text: "Quit Beth, then open it from the Applications folder. "
                + "The previous version is in ~/Library/Application Support/Beth/updates/previous.")
    }

    static var shutdown: (@MainActor () async -> Void)?
    static var confirmEndingPrograms: @MainActor () -> Bool = { true }

    static func perform(failure: Failure = .afterUpdate) {
        Task {
            if let shutdown { await ServerShutdown().run(shutdown) }
            AppLaunch.session.markCleanExit()
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.createsNewApplicationInstance = true
            InstanceLock.shared.release()
            do {
                _ = try await NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration)
                exit(0)
            } catch {
                _ = InstanceLock.shared.acquire()
                AppLaunch.session.reopen()
                report(failure)
            }
        }
    }

    private static func report(_ failure: Failure) {
        let alert = NSAlert()
        alert.messageText = failure.title
        alert.informativeText = failure.text
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }
}
