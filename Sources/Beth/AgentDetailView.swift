import BethCore
import SwiftUI

struct AgentDetailView: View {
    let snapshot: SessionSnapshot
    let coordinator: AgentCoordinator

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                actions
                Divider()
                fields
                if !snapshot.lastAssistantText.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Last message from Claude")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Text(snapshot.lastAssistantText)
                            .textSelection(.enabled)
                    }
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationTitle(snapshot.title)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(snapshot.title)
                .font(.title2.weight(.semibold))
                .textSelection(.enabled)
            Label(snapshot.isLive ? snapshot.status.accessibilityLabel : "Not running", systemImage: snapshot.status.symbolName)
                .foregroundStyle(snapshot.status.color)
        }
    }

    private var actions: some View {
        HStack {
            if coordinator.canJump(snapshot) {
                Button("Jump to pane") { coordinator.jump(snapshot) }
            }
            Button("Resume in Beth") { coordinator.resume(snapshot, isFork: false) }
            Button("Fork in Beth") { coordinator.resume(snapshot, isFork: true) }
        }
    }

    private var fields: some View {
        Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 6) {
            field("Folder", snapshot.cwd)
            field("Branch", snapshot.branch)
            field("Config", snapshot.configLabel)
            field("Session", snapshot.id)
        }
    }

    private func field(_ label: String, _ value: String) -> some View {
        GridRow {
            Text(label).foregroundStyle(.secondary)
            Text(value.isEmpty ? "Unknown" : value)
                .textSelection(.enabled)
                .font(.callout.monospaced())
        }
    }
}
