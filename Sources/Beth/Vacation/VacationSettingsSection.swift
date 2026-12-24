import BethCore
import SwiftUI

struct VacationSettingsSection: View {
    let coordinator: VacationCoordinator

    var body: some View {
        let store = coordinator.store
        Section("Vacation Mode") {
            Toggle(
                "Vacation Mode",
                isOn: Binding(get: { store.isEnabled }, set: { store.setEnabled($0) })
            )
            .disabled(!store.isEnabled && !store.canEnable)
            .tooltip("Answers new direct messages and mentions in Slack for you until you turn it off or your return date comes.")
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: ControlCharacterSanitizer.singleLine(store.status.line))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                VacationProblemRetryButton(store: store)
            }
            if let note = store.mentionsNote {
                Text(verbatim: note)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Text(
                "While Vacation Mode is on, Beth answers each new one-to-one Slack message and each new mention of you with your away note, "
                    + "as you. It answers each person or thread once. Vacation Mode replaces the Focus auto-reply while it is on. "
                    + "It needs the Slack user token scopes chat:write and search:read."
            )
            .font(.callout)
            .foregroundStyle(.secondary)
            VacationMessageFields(settings: coordinator.settings.vacation)
            VacationReturnDateFields(store: store, settings: coordinator.settings.vacation)
            VacationReplyPreviewView(text: store.replyPreview)
        }
    }
}

private struct VacationMessageFields: View {
    @Bindable var settings: VacationSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            TextField("Away message", text: $settings.message, prompt: Text(VacationReplyTemplate.defaultMessage))
                .textFieldStyle(.roundedBorder)
            Text("One line. Leave it empty to send the default text. It holds at most \(VacationReplyTemplate.maximumLength) characters.")
                .font(.caption)
                .foregroundStyle(.secondary)
            if settings.customMessage != nil {
                Button("Use the default text") { settings.resetMessage() }
                    .buttonStyle(.link)
            }
        }
    }
}

private struct VacationReturnDateFields: View {
    let store: VacationStore
    @Bindable var settings: VacationSettings

    var body: some View {
        Toggle(
            "Say when I am back",
            isOn: Binding(get: { settings.returnDateEnabled }, set: { store.setReturnDateEnabled($0) })
        )
        .tooltip("Adds your return date to the reply and turns Vacation Mode off by itself when that day starts.")
        if settings.returnDateEnabled {
            DatePicker(
                "Return date",
                selection: Binding(get: { store.returnDate }, set: { store.setReturnDate($0) }),
                in: store.earliestReturnDate...,
                displayedComponents: .date
            )
            .environment(\.calendar, store.calendar)
            .environment(\.timeZone, store.calendar.timeZone)
            Text("Vacation Mode turns itself off when the return date starts, at midnight, so Beth stops answering on the day you are back.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

private struct VacationReplyPreviewView: View {
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Preview of the reply")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(verbatim: text)
                .font(.callout)
                .textSelection(.enabled)
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 8))
        }
        .accessibilityElement(children: .combine)
    }
}
