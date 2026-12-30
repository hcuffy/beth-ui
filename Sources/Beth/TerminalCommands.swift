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
            Button("Next Tab") {
                opener.terminalStore.selectAdjacentTab(offset: 1)
            }
            .keyboardShortcut("]", modifiers: [.command, .shift])
            Button("Previous Tab") {
                opener.terminalStore.selectAdjacentTab(offset: -1)
            }
            .keyboardShortcut("[", modifiers: [.command, .shift])
            Button("Close Tab") {
                closeTabOrWindow()
            }
            .keyboardShortcut("w", modifiers: .command)
        }
    }

    private func closeTabOrWindow() {
        if registry.isTerminalFocused {
            opener.terminalStore.requestCloseSelectedTab()
        } else {
            NSApplication.shared.keyWindow?.performClose(nil)
        }
    }
}
