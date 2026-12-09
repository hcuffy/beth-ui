import BethCore
import SwiftUI

struct GlobalHotkeySettingsSection: View {
    let host: GlobalHotkeyHost

    var body: some View {
        @Bindable var settings = host.settings
        Section("Global hotkey") {
            Toggle("Show or hide Beth with a hotkey", isOn: $settings.isEnabled)
                .onChange(of: settings.isEnabled) { host.apply() }
                .tooltip("Press the shortcut from any app to show Beth. Press it again to hide Beth.")
            if settings.isEnabled {
                LabeledContent("Shortcut") {
                    HStack {
                        Text(settings.combination?.displayString ?? "None")
                            .foregroundStyle(settings.combination == nil ? .secondary : .primary)
                        GlobalHotkeyRecorderView(host: host)
                        presetMenu
                        Button("Clear") { host.select(nil) }
                            .disabled(settings.combination == nil)
                            .tooltip("Remove the global hotkey. Beth stays reachable from the menu bar.")
                    }
                }
                if let hint = host.recordingHint {
                    Text(hint)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                if let message = rejectionMessage {
                    Text(message)
                        .font(.callout)
                        .foregroundStyle(.red)
                }
            }
        }
        .onDisappear { host.stopRecording() }
    }

    private var presetMenu: some View {
        Menu("Presets") {
            ForEach(GlobalHotkeyChoice.allCases) { choice in
                Button(choice.title) { host.select(choice.combination) }
            }
        }
        .fixedSize()
        .tooltip("Pick one of the common shortcuts.")
    }

    private var rejectionMessage: String? {
        if let rejected = host.rejected {
            let reason = "\(rejected.displayString) is already used by macOS or another app."
            guard let active = host.active else {
                return "\(reason) Record another shortcut, or free it in System Settings, Keyboard Shortcuts."
            }
            return "\(reason) Beth keeps using \(active.displayString)."
        }
        return nil
    }
}
