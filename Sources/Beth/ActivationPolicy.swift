import AppKit
import BethCore

@MainActor
enum ActivationPolicy {
    private static var openWindowCount = 0

    static func windowOpened() {
        openWindowCount += 1
        apply()
        NSApplication.shared.activate()
    }

    static func windowClosed() {
        openWindowCount = max(openWindowCount - 1, 0)
        apply()
    }

    static func apply() {
        let showsDockIcon = UserDefaults.standard.bool(forKey: AppSettings.showDockIconKey)
        NSApplication.shared.setActivationPolicy(showsDockIcon || openWindowCount > 0 ? .regular : .accessory)
    }

    static func bringToFront() {
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.activate()
    }
}
