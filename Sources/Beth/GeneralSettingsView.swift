import AppKit
import BethCore
import SwiftUI

struct GeneralSettingsView: View {
    @Bindable var settings: AppSettings
    let hotkeyHost: GlobalHotkeyHost
    let updateStore: UpdateStore
    @AppStorage(TooltipSettings.key) private var showsTooltips = true

    var body: some View {
        Form {
            Section("Startup") {
                LaunchAtLoginToggle()
                    .tooltip("Starts Beth in the menu bar when you log in to this Mac.")
                Toggle("Show Dock icon", isOn: $settings.showDockIcon)
                    .onChange(of: settings.showDockIcon) { _, _ in
                        ActivationPolicy.apply()
                    }
                    .tooltip("Off keeps Beth in the menu bar only.")
            }
            Section("Appearance and help") {
                Toggle("Show tooltips when the pointer rests on a control", isOn: $showsTooltips)
                    .tooltip("Short hints like this one. Turn off once you know your way around.")
            }
            UpdatesSettingsSection(store: updateStore)
            GlobalHotkeySettingsSection(host: hotkeyHost)
            BethCommandInstallSection()
            UninstallSection()
        }
        .formStyle(.grouped)
    }
}
