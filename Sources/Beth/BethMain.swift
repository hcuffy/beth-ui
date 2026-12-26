import AppKit
import BethCore
import SwiftUI

@main
enum BethMain {
    @MainActor
    static func main() {
        UserDefaults.standard.register(defaults: ["NSApplicationCrashOnExceptions": true])
        guard InstanceLock.shared.acquire() != .heldElsewhere else {
            activateRunningCopy()
            return
        }
        var request = LaunchRequest(
            isSafeModeRequested: LaunchContext.isSafeModeRequested(
                arguments: CommandLine.arguments, isShiftHeld: NSEvent.modifierFlags.contains(.shift)),
            didResetFail: false)
        if let domain = Bundle.main.bundleIdentifier {
            request.didResetFail = !resetSettingsIfRequested(domain: domain)
            request.environment = LaunchEnvironment(
                appVersion: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0",
                isOnlyCopy: NSRunningApplication.runningApplications(withBundleIdentifier: domain).count < 2)
        }
        AppLaunch.begin(request)
        BethApp.main()
    }

    @MainActor
    private static func activateRunningCopy() {
        guard let domain = Bundle.main.bundleIdentifier else { return }
        NSRunningApplication.runningApplications(withBundleIdentifier: domain)
            .first { $0 != NSRunningApplication.current }?
            .activate()
    }

    @MainActor
    private static func resetSettingsIfRequested(domain: String) -> Bool {
        let isRequested = SettingsReset.isRequested(
            arguments: CommandLine.arguments, isOptionHeld: NSEvent.modifierFlags.contains(.option))
        guard isRequested else { return true }
        do {
            try SettingsReset(domain: domain).run()
            return true
        } catch {
            return false
        }
    }
}
