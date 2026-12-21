import AppKit
import BethCore

@MainActor
final class BethApplicationDelegate: NSObject, NSApplicationDelegate {
    var shutdownServers: (@MainActor () async -> Void)?
    var installPendingUpdate: (@MainActor () -> Void)?

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let shutdownServers else { return .terminateNow }
        Task {
            await ServerShutdown().run(shutdownServers)
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    func applicationWillTerminate(_ notification: Notification) {
        installPendingUpdate?()
        RunMarker().finish()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        ActivationPolicy.apply()
        NotificationService.shared.installDelegate()
    }
}
