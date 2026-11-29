import AppKit
import BethCore
import SwiftUI

struct TerminalCommands: Commands {
    let opener: TerminalOpener
    let registry: TerminalViewRegistry

    var body: some Commands {
        CommandMenu("Terminal") {
            Button(opener.terminalStore.isDrawerVisible ? "Hide Terminal" : "Show Terminal") {
                opener.terminalStore.toggleDrawer()
            }
            .keyboardShortcut("j", modifiers: .command)
            Button("New Terminal Tab") {
                opener.openNewTab()
            }
            .keyboardShortcut("t", modifiers: .command)
            Button("Close Tab") {
                closeTabOrWindow()
            }
            .keyboardShortcut("w", modifiers: .command)
        }
    }

    private func closeTabOrWindow() {
        if registry.isTerminalFocused {
            opener.terminalStore.closeSelectedTab()
        } else {
            NSApplication.shared.keyWindow?.performClose(nil)
        }
    }
}
