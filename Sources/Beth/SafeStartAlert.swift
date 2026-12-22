import AppKit

enum SafeStartChoice {
    case keepSettings
    case resetSettings
    case pauseBackgroundChecks
}

@MainActor
enum SafeStartAlert {
    static func ask() -> SafeStartChoice {
        switch run(makeQuestion()) {
        case .alertSecondButtonReturn: .resetSettings
        case .alertThirdButtonReturn: .pauseBackgroundChecks
        default: .keepSettings
        }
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
            + "Your tokens, accounts and local tasks stay.\n\n"
            + "If Beth keeps closing, start with background checks paused: Slack, Focus auto-reply, Tasks, TMetric, "
            + "MCP widgets and updates wait until you resume them, so you can change settings first."
        alert.addButton(withTitle: "Keep settings")
        let reset = alert.addButton(withTitle: "Reset settings")
        reset.hasDestructiveAction = true
        reset.bezelColor = .systemRed
        alert.addButton(withTitle: "Pause background checks")
        return alert
    }

    private static func run(_ alert: NSAlert) -> NSApplication.ModalResponse {
        NSApplication.shared.activate()
        alert.window.level = .floating
        return alert.runModal()
    }
}
