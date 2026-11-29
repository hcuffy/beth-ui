import AppKit
import BethCore
import SwiftUI

struct CalendarSettingsView: View {
    @Bindable var settings: AppSettings
    let store: CalendarStore
    let coordinator: CalendarCoordinator

    var body: some View {
        Form {
            Section {
                Toggle(
                    "Remind me of meetings",
                    isOn: Binding(
                        get: { settings.calendarRemindersEnabled },
                        set: { newValue in Task { await coordinator.setEnabled(newValue) } }
                    ))
                accessRow
            }
            if settings.calendarRemindersEnabled {
                Section("Reminders") {
                    Picker("Remind me", selection: $settings.calendarLeadMinutes) {
                        ForEach(AppSettings.calendarLeadMinuteOptions, id: \.self) { minutes in
                            Text("\(minutes) min before").tag(minutes)
                        }
                    }
                    Toggle("Time-sensitive meeting reminders", isOn: $settings.calendarTimeSensitive)
                }
                calendarSections
            }
            Section {
                Text("Add your Outlook or Google account in System Settings → Internet Accounts to see it here.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .onAppear { store.refreshAccessState() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            store.refreshAccessState()
        }
    }

    @ViewBuilder
    private var accessRow: some View {
        switch store.accessState {
        case .granted:
            Label("Calendar access granted.", systemImage: "checkmark.circle")
                .font(.callout)
                .foregroundStyle(.secondary)
        case .notDetermined:
            Text("Beth asks for calendar access when you turn this on.")
                .font(.callout)
                .foregroundStyle(.secondary)
        case .denied:
            Label("Calendar access is denied.", systemImage: "exclamationmark.triangle.fill")
                .font(.callout)
                .foregroundStyle(.red)
            Button("Open Privacy & Security settings") { coordinator.openPrivacySettings() }
        case .restricted:
            Label("Calendar access is restricted on this Mac.", systemImage: "lock.fill")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var calendarSections: some View {
        ForEach(store.calendarGroups) { group in
            Section(group.sourceTitle) {
                ForEach(group.calendars) { calendar in
                    Toggle(
                        isOn: Binding(
                            get: { store.isCalendarIncluded(calendar.id) },
                            set: { store.setCalendar(calendar.id, isIncluded: $0) }
                        )
                    ) {
                        HStack(spacing: 6) {
                            CalendarColorDot(color: calendar.color)
                            Text(calendar.title)
                        }
                    }
                }
            }
        }
    }
}
