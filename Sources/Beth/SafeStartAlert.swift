import AppKit

@MainActor
enum SafeStartAlert {
    static func askToReset() -> Bool {
        let alert = makeQuestion()
        return run(alert) == .alertSecondButtonReturn
    }

    static func reportFailedReset() {
        let alert = NSAlert()
        alert.messageText = "Your settings were not reset"
        alert.informativeText = "Beth could not save a copy of them first, so it kept them."
        _ = run(alert)
    }

    private static func makeQuestion() -> NSAlert {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Beth did not close properly last time"
        alert.informativeText =
            "If Beth was frozen, resetting its settings can help. A copy of your settings is saved first. "
            + "Your tokens, accounts and local tasks stay."
        alert.addButton(withTitle: "Keep settings")
        let reset = alert.addButton(withTitle: "Reset settings")
        reset.hasDestructiveAction = true
        reset.bezelColor = .systemRed
        return alert
    }

    private static func run(_ alert: NSAlert) -> NSApplication.ModalResponse {
        NSApplication.shared.activate()
        alert.window.level = .floating
        return alert.runModal()
    }
}
