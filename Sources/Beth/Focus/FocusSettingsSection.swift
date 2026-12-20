import BethCore
import SwiftUI

struct FocusSettingsSection: View {
    let coordinator: FocusCoordinator

    var body: some View {
        let store = coordinator.store
        let settings = Bindable(coordinator.settings)
        Section("Focus") {
            Toggle(
                "Focus auto-reply",
                isOn: Binding(get: { store.isEnabled }, set: { store.setEnabled($0) })
            )
            .tooltip("Answers new direct messages in Slack for you while Focus is on.")
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: ControlCharacterSanitizer.singleLine(store.status.line))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                FocusProblemRetryButton(store: store)
            }
            Text(
                "While Focus is on, Beth answers each new one-to-one Slack message with a short note that you are focused, as you. "
                    + "It needs the Slack user token scope chat:write."
            )
            .font(.callout)
            .foregroundStyle(.secondary)
            Toggle("Include task name", isOn: settings.focusIncludesTaskName)
                .tooltip("Adds your running TMetric task and its start time to the reply.")
            FocusReplyStyleFields(style: coordinator.settings.focusReply)
            FocusReplyPreviewView(preview: store.replyPreview, includesTaskName: coordinator.settings.focusIncludesTaskName)
            Toggle("Speak Focus reminders", isOn: settings.focusSpeaksReminders)
                .tooltip("When you switch or stop your timer, Beth says who still waits for your reply.")
            Text(
                "When you switch or stop your timer, Beth names who still waits. Spoken reminders work even when "
                    + "\"Read agent alerts aloud\" is off, and they stay quiet during quiet hours."
            )
            .font(.callout)
            .foregroundStyle(.secondary)
        }
    }
}

private struct FocusReplyPreviewView: View {
    let preview: FocusReplyPreview
    let includesTaskName: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Preview of the reply")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(verbatim: preview.text)
                .font(.callout)
                .textSelection(.enabled)
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 8))
            Text(verbatim: caption)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    private var caption: String {
        guard includesTaskName else { return "The reply names no task. It says only that you are focused." }
        let source = preview.usesSampleTask ? "A sample task is shown because no timer runs." : "Your running timer is shown."
        return "The reply includes your running TMetric task name and its start time. " + source
    }
}

private struct FocusReplyStyleFields: View {
    @Bindable var style: FocusReplySettings

    var body: some View {
        Picker("Pronoun in the reply", selection: $style.pronoun) {
            ForEach(FocusReplyPronoun.allCases) { pronoun in
                Text(pronoun.label).tag(pronoun)
            }
        }
        .tooltip("Used when the reply speaks about you and when it says Beth will notify you.")
        VStack(alignment: .leading, spacing: 4) {
            TextField(
                "Reply text", text: $style.template, prompt: Text(FocusReplyTemplate.defaultTemplate), axis: .vertical
            )
            .lineLimit(2...5)
            .textFieldStyle(.roundedBorder)
            Text("Empty uses the default text. Fill in \(FocusReplyTemplate.placeholders.joined(separator: ", ")) where you want them.")
                .font(.caption)
                .foregroundStyle(.secondary)
            if style.customTemplate != nil {
                Button("Use the default text") { style.resetTemplate() }
                    .buttonStyle(.link)
            }
        }
    }
}
