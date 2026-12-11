import BethCore
import SwiftUI

struct NotificationMuteMenu: View {
    @Bindable var settings: AppSettings

    var body: some View {
        if settings.quietHours.isMuted(at: Date()) {
            Button {
                settings.mutedUntil = nil
            } label: {
                Label(unmuteTitle, systemImage: "bell.slash.fill").frame(maxWidth: .infinity)
            }
            .tooltip("Turn notifications and spoken alerts back on.")
        } else {
            Menu {
                ForEach(MuteDuration.allCases, id: \.self) { duration in
                    Button(duration.title) { settings.mutedUntil = duration.end(from: Date()) }
                }
            } label: {
                Label("Mute notifications", systemImage: "bell.slash").frame(maxWidth: .infinity)
            }
            .tooltip("Silence all notifications and spoken alerts for a while. Items still appear in the Inbox.")
        }
    }

    private var unmuteTitle: String {
        guard let mutedUntil = settings.mutedUntil, mutedUntil != .distantFuture else { return "Unmute notifications" }
        return "Unmute (muted until \(mutedUntil.formatted(date: .omitted, time: .shortened)))"
    }
}
