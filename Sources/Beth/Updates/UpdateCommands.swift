import BethCore
import SwiftUI

struct UpdateCommands: Commands {
    let store: UpdateStore
    let appModel: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(after: .appInfo) {
            Button("Check for Updates…") {
                appModel.selection = .settings
                appModel.settingsTab = .general
                openWindow(id: "main")
                ActivationPolicy.bringToFront()
                Task { await store.checkForUpdates(isManual: true) }
            }
            .disabled(store.state.isBusy)
        }
    }
}
