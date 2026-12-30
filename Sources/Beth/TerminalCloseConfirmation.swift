import AppKit
import BethCore

@MainActor
enum TerminalCloseConfirmation {
    static func confirm(_ tabs: [TerminalTab]) -> Bool {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = tabs.count == 1 ? "A program is still running" : "Programs are still running"
        alert.informativeText = "Closing will end what runs in: \(tabs.map(\.title).joined(separator: ", "))."
        alert.addButton(withTitle: "End and Close")
        alert.addButton(withTitle: "Cancel")
        ActivationPolicy.bringToFront()
        return alert.runModal() == .alertFirstButtonReturn
    }
}
