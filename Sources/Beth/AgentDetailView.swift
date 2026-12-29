import BethCore
import SwiftUI

struct AgentDetailView: View {
    let snapshot: SessionSnapshot
    let coordinator: AgentCoordinator
    var opening: SessionSearchOpening?
    @State private var scrollPosition: Int?

    var body: some View {
        ScrollView {
            content
        }
        .scrollPosition(id: $scrollPosition, anchor: .center)
        .navigationTitle(snapshot.title)
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 16) {
            header
            actions
            paneNotice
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
            AgentConversationView(snapshot: snapshot, opening: opening, scrollPosition: $scrollPosition)
                .id(snapshot.id)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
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

    @ViewBuilder
    private var paneNotice: some View {
        if snapshot.isPaneAmbiguous {
            Label("\(PanePolicy.ambiguousMessage) Jump to pane and replies are off.", systemImage: "exclamationmark.triangle")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    private var actions: some View {
        HStack(alignment: .top) {
            if coordinator.canJump(snapshot) {
                Button("Jump to pane") { coordinator.jump(snapshot) }
            }
            if snapshot.canResume {
                Button("Resume in Beth") { coordinator.resume(snapshot, isFork: false) }
                Button("Fork in Beth") { coordinator.resume(snapshot, isFork: true) }
            } else {
                Text(verbatim: SessionResumeError.unreadableTranscript.message).foregroundStyle(.secondary)
            }
            if snapshot.isLive {
                AgentStopButton(snapshot: snapshot, flow: coordinator.stopFlow)
            }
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
