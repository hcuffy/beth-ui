import AppKit
import SwiftUI

struct MainWindowToolbar: ToolbarContent {
    let opener: TerminalOpener

    var body: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            Button {
                opener.appModel.isPaletteVisible.toggle()
            } label: {
                Label("Command palette", systemImage: "command")
            }
            .help("Command palette (⌘K)")

            Button {
                opener.terminalStore.toggleDrawer()
            } label: {
                Label(opener.terminalStore.isDrawerVisible ? "Hide terminal" : "Show terminal", systemImage: "rectangle.bottomthird.inset.filled")
            }
            .help(opener.terminalStore.isDrawerVisible ? "Hide terminal (⌘J)" : "Show terminal (⌘J)")

            Button {
                opener.openNewTab()
            } label: {
                Label("New terminal", systemImage: "terminal")
            }
            .help("New terminal (⌘T)")

            Button {
                opener.appModel.selection = .settings
            } label: {
                Label("Settings", systemImage: "gearshape")
            }
            .help("Settings (⌘,)")

            Button(role: .destructive) {
                NSApplication.shared.terminate(nil)
            } label: {
                Label("Quit Beth", systemImage: "power")
            }
            .help("Quit Beth (⌘Q)")
        }
    }
}
