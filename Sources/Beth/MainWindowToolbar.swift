import AppKit
import SwiftUI

struct MainWindowToolbar: ToolbarContent {
    let opener: TerminalOpener

    var body: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            VoiceControlToolbarButton()

            Button {
                opener.appModel.isPaletteVisible.toggle()
            } label: {
                Label("Command palette", systemImage: "command")
            }
            .tooltip("Command palette (⌘K)")

            Button {
                opener.terminalStore.toggleDrawer()
            } label: {
                Label(opener.terminalStore.isDrawerVisible ? "Hide terminal" : "Show terminal", systemImage: "rectangle.bottomthird.inset.filled")
            }
            .tooltip(opener.terminalStore.isDrawerVisible ? "Hide terminal (⌘J)" : "Show terminal (⌘J)")

            Button {
                opener.openNewTab()
            } label: {
                Label("New terminal", systemImage: "terminal")
            }
            .tooltip("New terminal (⌘T)")

            Button {
                opener.appModel.selection = .settings
            } label: {
                Label("Settings", systemImage: "gearshape")
            }
            .tooltip("Settings (⌘,)")
        }
    }
}
