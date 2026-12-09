import BethCore
import SwiftUI

struct MeetingRowView: View {
    let event: CalendarEvent
    let formatter: ReminderFormatter
    let coordinator: CalendarCoordinator

    var body: some View {
        HStack(spacing: 8) {
            Text(formatter.time(event.startDate))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(minWidth: 64, alignment: .leading)
            CalendarColorDot(color: event.calendar.color)
            Text(event.displayTitle)
                .lineLimit(1)
            Spacer(minLength: 8)
            if let joinUrl = event.joinUrl {
                Button("Join") { coordinator.join(joinUrl) }
                    .buttonStyle(.borderless)
                    .controlSize(.small)
            }
        }
    }
}
