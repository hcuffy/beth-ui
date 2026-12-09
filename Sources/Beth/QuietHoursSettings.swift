import BethCore
import SwiftUI

struct QuietHoursSettings: View {
    @Bindable var settings: AppSettings

    var body: some View {
        Toggle("Quiet hours (no notifications)", isOn: $settings.quietHoursEnabled)
        if settings.quietHoursEnabled {
            DatePicker("From", selection: time($settings.quietHoursStartMinute), displayedComponents: .hourAndMinute)
            DatePicker("Until", selection: time($settings.quietHoursEndMinute), displayedComponents: .hourAndMinute)
            Text(
                "Applies to Slack, task, agent and remote connector notifications. Items still appear in the Inbox. A remote connector request that cannot be shown during quiet hours is refused and nothing is done."
            )
            .font(.callout)
            .foregroundStyle(.secondary)
        }
    }

    private func time(_ minute: Binding<Int>) -> Binding<Date> {
        Binding(
            get: {
                Calendar.current.date(bySettingHour: minute.wrappedValue / 60, minute: minute.wrappedValue % 60, second: 0, of: Date()) ?? Date()
            },
            set: { date in
                let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
                minute.wrappedValue = QuietHours.clamped((parts.hour ?? 0) * 60 + (parts.minute ?? 0))
            })
    }
}
