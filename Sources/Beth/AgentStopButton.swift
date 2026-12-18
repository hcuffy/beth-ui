import BethCore
import SwiftUI

struct AgentStopButton: View {
    let snapshot: SessionSnapshot
    let flow: SessionStopFlow

    var body: some View {
        let availability = flow.availability(for: snapshot)
        VStack(alignment: .leading, spacing: 4) {
            Button("Stop session", role: .destructive) { flow.request(snapshot) }
                .disabled(availability != .available)
            if case .unavailable(let reason) = availability {
                Text(reason)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
