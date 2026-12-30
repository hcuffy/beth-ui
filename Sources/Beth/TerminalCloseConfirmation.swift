import AppKit
import BethCore

@MainActor
enum TerminalCloseConfirmation {
    static func confirm(_ tabs: [TerminalTab], ending: TerminalEnding) -> Bool {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = tabs.count == 1 ? "A program is still running" : "Programs are still running"
        alert.informativeText = "\(ending == .quitting ? "Quitting" : "Closing") will end what runs in: \(tabs.map(\.title).joined(separator: ", "))."
        alert.addButton(withTitle: ending == .quitting ? "End and Quit" : "End and Close")
        alert.addButton(withTitle: "Cancel")
        ActivationPolicy.bringToFront()
        let response = alert.runModal()
        ActivationPolicy.apply()
        return response == .alertFirstButtonReturn
    }
}
