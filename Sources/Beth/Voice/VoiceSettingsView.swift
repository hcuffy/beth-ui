import BethCore
import SwiftUI

struct VoiceSettingsView: View {
    @Bindable var settings: AppSettings

    private var display: DisplayPreferences { settings.preferences.display }
    @State private var permissions = VoicePermissions(microphone: .notDetermined, speechRecognition: .notDetermined)
    @State private var hasGlobalAccess = PushToTalkMonitor.hasGlobalAccess
    @State private var speaksFeedback = false

    var body: some View {
        Form {
            Section("Voice input") {
                Toggle("Turn on voice input", isOn: $settings.voiceEnabled)
                    .onChange(of: settings.voiceEnabled) { VoiceCoordinator.shared.apply() }
                Picker("When you let go", selection: $settings.voiceReleaseAction) {
                    ForEach(VoiceReleaseAction.allCases) { action in Text(action.title).tag(action) }
                }
                Text(
                    "Hold the key, speak, and let go. Beth turns your speech into text on this Mac. With Run commands, a clear match from ⌘K runs, \"reply to <agent>: …\" asks before it sends, anything else that changes something asks first, and anything unclear opens ⌘K with your words. If the cursor is in a Beth text field or the terminal when you start, the text is typed there instead; Beth never presses Return for you. Nothing is sent anywhere."
                )
                .font(.callout)
                .foregroundStyle(.secondary)
            }
            Section("Voice Control") {
                Text(
                    "Voice Control listens all the time until you stop it. Start it with \(AppShortcut.voiceControl.keys), the toolbar button or the menu bar panel. It needs voice input turned on, and English or German. It turns itself off when the screen locks, the Mac sleeps, you switch users, or nothing has matched for 5 minutes. It is always off when Beth starts."
                )
                .font(.callout)
                .foregroundStyle(.secondary)
                Toggle("Speak command feedback", isOn: $speaksFeedback)
                    .onChange(of: speaksFeedback) { settings.preferences.voiceControl.speaksFeedback = speaksFeedback }
                Text(
                    "Beth says what it did, what it asks you to confirm, or why it could not run a command. It stops listening while it speaks. Off by default."
                )
                .font(.callout)
                .foregroundStyle(.secondary)
            }
            Section("Spoken alerts") {
                Toggle("Read agent alerts aloud", isOn: $settings.speaksAlerts)
                    .disabled(!settings.notifyWhenAgentNeedsMe)
                Text(
                    "When an agent waits or needs permission, Beth says so, for example \"ABC-123 agent is waiting\". It needs \"Notify when an agent needs me\" to be on and stays silent during quiet hours. Off by default."
                )
                .font(.callout)
                .foregroundStyle(.secondary)
            }
            Section("Push to talk") {
                Picker("Hold this key", selection: $settings.pushToTalkKey) {
                    ForEach(PushToTalkKey.allCases) { key in Text(key.title).tag(key) }
                }
                .onChange(of: settings.pushToTalkKey) { VoiceCoordinator.shared.apply() }
                languagePicker
                globalKeyRow
            }
            Section("Permissions") {
                ForEach(VoicePermissionKind.allCases, id: \.self) { kind in
                    permissionRow(kind)
                }
                Text("Beth asks the first time you use voice, not when it starts.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .task { await refresh() }
        .onAppear {
            hasGlobalAccess = PushToTalkMonitor.hasGlobalAccess
            speaksFeedback = settings.preferences.voiceControl.speaksFeedback
        }
    }

    private var languageBinding: Binding<SpeechLanguage> {
        Binding(
            get: { display.voiceLanguage(supported: SystemSpeechLocales.identifiers, currentLocale: Locale.current.identifier) },
            set: { language in
                display.chooseVoiceLanguage(language)
                VoiceCoordinator.shared.apply()
            }
        )
    }

    private var languagePicker: some View {
        VStack(alignment: .leading, spacing: 4) {
            Picker("Language", selection: languageBinding) {
                ForEach(
                    VoiceLanguageCatalog.options(
                        supported: SystemSpeechLocales.identifiers, selected: languageBinding.wrappedValue, displayLocale: .current)
                ) { language in
                    Text(language.title).tag(language)
                }
            }
            Text("Commands work in English and German. In other languages, anything unclear opens ⌘K with your words.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    private var globalKeyRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label {
                Text(hasGlobalAccess ? "The key works in every app." : "The key works only while Beth is in front.")
            } icon: {
                Image(systemName: hasGlobalAccess ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .foregroundStyle(hasGlobalAccess ? .green : .orange)
            }
            if !hasGlobalAccess {
                Text("To use it in every app, allow Beth under System Settings → Privacy & Security → Input Monitoring.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Button("Allow in every app") {
                    PushToTalkMonitor.requestGlobalAccess()
                    hasGlobalAccess = PushToTalkMonitor.hasGlobalAccess
                }
            }
        }
    }

    private func permissionRow(_ kind: VoicePermissionKind) -> some View {
        let status = permissions.status(of: kind)
        return HStack {
            Label(kind.title, systemImage: symbol(for: status))
                .foregroundStyle(color(for: status))
            Spacer()
            Text(verbatim: text(for: status))
                .foregroundStyle(.secondary)
            if status == .denied, let url = URL(string: kind.settingsUrl) {
                Button("Open System Settings") { NSWorkspace.shared.open(url) }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func refresh() async {
        permissions = await SystemVoicePermissions().current()
    }

    private func text(for status: VoicePermissionStatus) -> String {
        switch status {
        case .notDetermined: "Not asked yet"
        case .granted: "Allowed"
        case .denied: "Off"
        case .restricted: "Restricted by this Mac"
        }
    }

    private func symbol(for status: VoicePermissionStatus) -> String {
        switch status {
        case .notDetermined: "questionmark.circle"
        case .granted: "checkmark.circle.fill"
        case .denied, .restricted: "xmark.octagon.fill"
        }
    }

    private func color(for status: VoicePermissionStatus) -> Color {
        switch status {
        case .notDetermined: .secondary
        case .granted: .green
        case .denied, .restricted: .red
        }
    }
}
