import AppKit
import BethCore

@MainActor
final class BethApplicationDelegate: NSObject, NSApplicationDelegate {
    var shutdownServers: (@MainActor () async -> Void)?

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let shutdownServers else { return .terminateNow }
        Task {
            await shutdownServers()
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    func applicationWillTerminate(_ notification: Notification) {
        RunMarker().finish()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let showDockIcon = UserDefaults.standard.bool(forKey: AppSettings.showDockIconKey)
        NSApplication.shared.setActivationPolicy(showDockIcon ? .regular : .accessory)
        NotificationService.shared.installDelegate()
    }
}
