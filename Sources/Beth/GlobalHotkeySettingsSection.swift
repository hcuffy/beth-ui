import BethCore
import SwiftUI

struct GlobalHotkeySettingsSection: View {
    let host: GlobalHotkeyHost

    var body: some View {
        @Bindable var settings = host.settings
        Section("Global hotkey") {
            Toggle("Show or hide Beth with a hotkey", isOn: $settings.isEnabled)
                .onChange(of: settings.isEnabled) { host.apply() }
            if settings.isEnabled {
                Picker("Hotkey", selection: $settings.choice) {
                    ForEach(GlobalHotkeyChoice.allCases) { choice in Text(choice.title).tag(choice) }
                }
                .onChange(of: settings.choice) { host.apply() }
                if host.state == .taken {
                    Text(
                        "macOS or another app already uses this key combination. Pick another one, or free it in System Settings, Keyboard Shortcuts."
                    )
                    .font(.callout)
                    .foregroundStyle(.red)
                }
            }
        }
    }
}
