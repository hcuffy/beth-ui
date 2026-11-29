import BethCore
import SwiftUI

struct BethCommandInstallSection: View {
    @State private var model = BethCommandInstallModel()

    var body: some View {
        Section("Command line") {
            Button("Install `beth` command…") { model.prepare() }
            Text("Adds a `beth` command to your terminal: agents, tasks, jump, timer, slack and more. Beth's own terminal tabs have it already.")
                .font(.callout)
                .foregroundStyle(.secondary)
            if !model.message.isEmpty {
                Text(verbatim: model.message)
                    .font(.callout)
            }
            if !model.pathNote.isEmpty {
                Text(verbatim: model.pathNote)
                    .font(.callout)
                    .foregroundStyle(.orange)
                if let plan = model.profilePlan, plan.canApply {
                    Button("Add to \(plan.profilePath)…") { model.isConfirmingProfile = true }
                }
            }
        }
        .bethCommandInstallAlerts(model)
    }
}
