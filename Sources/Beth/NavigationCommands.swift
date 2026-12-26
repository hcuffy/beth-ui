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
            Button(VoiceControlCoordinator.shared.mode.isOn ? "Stop Voice Control" : "Start Voice Control") {
                VoiceControlCoordinator.shared.mode.toggle()
            }
            .keyboardShortcut("v", modifiers: [.control, .command])
            .disabled(!VoiceControlCoordinator.shared.canToggle)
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
