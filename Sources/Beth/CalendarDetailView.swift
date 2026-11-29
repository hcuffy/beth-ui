import BethCore
import SwiftUI

struct CalendarDetailView: View {
    let event: CalendarEvent
    let formatter: ReminderFormatter
    let coordinator: CalendarCoordinator

    var body: some View {
        Form {
            Section {
                Text(event.displayTitle).font(.title2.weight(.semibold))
                LabeledContent("When", value: formatter.timeRange(for: event))
                LabeledContent("Calendar") {
                    HStack(spacing: 6) {
                        CalendarColorDot(color: event.calendar.color)
                        Text("\(event.calendar.title) · \(event.calendar.sourceTitle)")
                    }
                }
                LabeledContent("Attendees", value: "\(event.attendeeCount)")
                if let location = event.location, !location.isEmpty {
                    LabeledContent("Location") { Text(verbatim: location).textSelection(.enabled) }
                }
            }
            if let joinUrl = event.joinUrl {
                Section {
                    Button("Join meeting") { coordinator.join(joinUrl) }
                }
            }
            if let notes = event.notes, !notes.isEmpty {
                Section("Notes") {
                    Text(verbatim: notes).textSelection(.enabled)
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle(event.displayTitle)
    }
}
