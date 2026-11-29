import AppKit
import BethCore

@MainActor
enum ActivationPolicy {
    private static var openWindowCount = 0

    static func windowOpened() {
        openWindowCount += 1
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.activate()
    }

    static func windowClosed() {
        openWindowCount = max(openWindowCount - 1, 0)
        let showDockIcon = UserDefaults.standard.bool(forKey: AppSettings.showDockIconKey)
        if openWindowCount == 0 && !showDockIcon {
            NSApplication.shared.setActivationPolicy(.accessory)
        }
    }

    static func bringToFront() {
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.activate()
    }
}
