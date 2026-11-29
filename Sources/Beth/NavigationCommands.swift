import BethCore
import SwiftUI

struct NavigationCommands: Commands {
    let appModel: AppModel
    let connectionStatus: ConnectionStatus

    var body: some Commands {
        CommandMenu("Go") {
            Button("Command Palette…") {
                appModel.isPaletteVisible.toggle()
            }
            .keyboardShortcut("k", modifiers: .command)
            Divider()
            ForEach(SidebarSection.visible(with: connectionStatus.services)) { section in
                Button(section.title) {
                    appModel.selection = section
                }
                .keyboardShortcut(KeyEquivalent(section.shortcutKey), modifiers: .command)
            }
        }
    }
}
