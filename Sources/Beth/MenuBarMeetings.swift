import BethCore
import SwiftUI

struct MenuBarNextMeeting: View {
    let store: CalendarStore
    let coordinator: CalendarCoordinator

    var body: some View {
        if let event = store.agenda.nextMeeting {
            VStack(alignment: .leading, spacing: 6) {
                Text("Next meeting")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    CalendarColorDot(color: event.calendar.color)
                    Text(event.displayTitle).lineLimit(1)
                    Spacer(minLength: 8)
                    Text(store.relativeLabel(for: event))
                        .foregroundStyle(.secondary)
                    if let joinUrl = event.joinUrl {
                        Button("Join") { coordinator.join(joinUrl) }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                    }
                }
            }
        }
    }
}

struct MenuBarTodaySection: View {
    let store: CalendarStore
    let coordinator: CalendarCoordinator

    private static let limit = 5

    var body: some View {
        if store.isRunning {
            VStack(alignment: .leading, spacing: 6) {
                Text("Today")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                let events = store.agenda.remainingToday(limit: Self.limit)
                if events.isEmpty {
                    Text("No more meetings today.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                ForEach(events) { event in
                    MeetingRowView(event: event, formatter: store.formatter, coordinator: coordinator)
                }
            }
        }
    }
}
