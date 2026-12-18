import BethCore
import SwiftUI

struct FocusSettingsSection: View {
    let coordinator: FocusCoordinator

    var body: some View {
        let store = coordinator.store
        Section("Focus") {
            Toggle(
                "Focus auto-reply",
                isOn: Binding(get: { store.isEnabled }, set: { store.setEnabled($0) })
            )
            .tooltip("Answers new direct messages in Slack for you while Focus is on.")
            Text(verbatim: ControlCharacterSanitizer.singleLine(store.status.line))
                .font(.callout)
                .foregroundStyle(.secondary)
            Text(
                "While Focus is on, Beth answers each new one-to-one Slack message with a short note that you are focused, as you. "
                    + "It needs the Slack user token scope chat:write. When you switch or stop your timer, Beth names who still waits."
            )
            .font(.callout)
            .foregroundStyle(.secondary)
        }
    }
}
