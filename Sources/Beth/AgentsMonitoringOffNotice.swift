import BethCore
import SwiftUI

struct AgentsMonitoringOffNotice: View {
    @Environment(AgentPreferences.self) private var preferences

    var body: some View {
        if !preferences.watchesSessions {
            HStack {
                Label("Watching for running sessions is off, so status comes from hooks only.", systemImage: "eye.slash")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Turn on") { preferences.watchesSessions = true }
                    .controlSize(.small)
                    .tooltip("Look for running Claude Code sessions again.")
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 4)
        }
    }
}
