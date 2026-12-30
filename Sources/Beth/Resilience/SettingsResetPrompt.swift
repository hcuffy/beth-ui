import AppKit
import BethCore

@MainActor
enum SettingsResetPrompt {
    static func run() {
        guard let domain = Bundle.main.bundleIdentifier, isConfirmed(), AppRelaunch.confirmEndingPrograms() else { return }
        do {
            try SettingsReset(domain: domain).run()
        } catch {
            show(title: "Your settings were not reset", text: "Beth could not save a copy of them first, so it kept them.")
            return
        }
        AppRelaunch.perform(
            failure: AppRelaunch.Failure(
                title: "Your settings were reset but Beth could not open again.",
                text: "Quit Beth, then open it from the Applications folder."))
    }

    private static func isConfirmed() -> Bool {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Reset Beth's settings?"
        alert.informativeText =
            "A copy of your settings is saved first. Your tokens, accounts and local tasks stay. Beth then opens again."
        alert.addButton(withTitle: "Cancel")
        let reset = alert.addButton(withTitle: "Reset settings")
        reset.hasDestructiveAction = true
        NSApplication.shared.activate()
        return alert.runModal() == .alertSecondButtonReturn
    }

    private static func show(title: String, text: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        NSApplication.shared.activate()
        alert.runModal()
    }
}
