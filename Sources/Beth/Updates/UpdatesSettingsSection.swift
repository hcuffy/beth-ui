import BethCore
import SwiftUI

struct UpdatesSettingsSection: View {
    let store: UpdateStore

    var body: some View {
        @Bindable var settings = store.settings
        Section("Updates") {
            LabeledContent("Version", value: UpdateStatusText.versionLine(source: store.source))
            Picker("Channel", selection: $settings.channel) {
                ForEach(UpdateChannel.allCases) { channel in
                    Text(channel.title).tag(channel)
                }
            }
            .tooltip("Stable gets tested releases only. Beta also gets early builds.")
            .onChange(of: settings.channel) { _, _ in
                Task { await store.channelChanged() }
            }
            Text(settings.channel.summary)
                .font(.caption)
                .foregroundStyle(.secondary)
            Toggle("Check for updates automatically", isOn: $settings.checksAutomatically)
                .tooltip("Asks GitHub once a day for the list of Beth releases. No other information is sent.")
            Toggle("Download and install updates automatically", isOn: $settings.installsAutomatically)
                .disabled(!settings.checksAutomatically || !store.source.canInstall)
                .tooltip("Downloads a new version in the background and installs it when you quit Beth.")
            actions
            Text(UpdateStatusText.status(for: store))
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var actions: some View {
        HStack {
            Button("Check Now") {
                Task { await store.checkForUpdates(isManual: true) }
            }
            .disabled(store.state.isBusy)
            .tooltip("Looks for a new version now.")
            if let release = store.state.release, !store.state.isBusy {
                Button(store.source.canInstall && release.isInstallable ? "Update and Restart" : "View Release") {
                    perform(on: release)
                }
                .tooltip("Installs Beth \(release.version) and opens it again.")
                Button("Skip This Version") { store.skipRelease() }
                    .tooltip("Stops automatic reminders about Beth \(release.version).")
            }
        }
    }

    private func perform(on release: UpdateRelease) {
        guard store.source.canInstall, release.isInstallable else {
            NSWorkspace.shared.open(release.pageUrl)
            return
        }
        guard AppRelaunch.confirmEndingPrograms() else { return }
        Task {
            if await store.updateNow() { AppRelaunch.perform() }
        }
    }
}
