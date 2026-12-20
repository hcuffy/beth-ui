import BethCore
import SwiftUI

struct CalendarListView: View {
    let store: CalendarStore
    let settings: AppSettings
    @Bindable var appModel: AppModel
    let coordinator: CalendarCoordinator

    var body: some View {
        content
            .navigationTitle("Calendar")
    }

    @ViewBuilder
    private var content: some View {
        if !store.isRunning {
            ContentUnavailableView {
                Label("Calendar reminders are off", systemImage: "calendar")
            } description: {
                Text(offDescription)
            } actions: {
                Button("Open Settings") {
                    ActivationPolicy.bringToFront()
                    appModel.settingsTab = .calendar
                    appModel.selection = .settings
                }
            }
        } else if store.agenda.days.allSatisfy({ $0.events.isEmpty }) {
            ContentUnavailableView("No meetings", systemImage: "calendar", description: Text("Nothing is scheduled for today or tomorrow."))
        } else {
            List(selection: $appModel.selectedMeetingId) {
                ForEach(store.agenda.days) { day in
                    Section(title(for: day)) {
                        if day.events.isEmpty {
                            Text("No meetings").foregroundStyle(.secondary)
                        }
                        ForEach(day.events) { event in
                            MeetingRowView(event: event, formatter: store.formatter, coordinator: coordinator)
                                .tag(event.id)
                        }
                    }
                }
            }
        }
    }

    private var offDescription: String {
        switch store.accessState {
        case .denied, .restricted: "Calendar access is not allowed. Allow it in System Settings, then turn on reminders in Settings → Calendar."
        default: "Turn on meeting reminders in Settings → Calendar to see today's and tomorrow's meetings here."
        }
    }

    private func title(for day: CalendarDay) -> String {
        let name = day.dayOffset == 0 ? "Today" : "Tomorrow"
        return "\(name), \(day.startDate.formatted(.dateTime.weekday(.wide).day().month(.abbreviated)))"
    }
}
