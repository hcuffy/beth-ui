import BethCore
import SwiftUI

struct TaskDetailView: View {
    let item: WorkItem
    let coordinator: TasksCoordinator
    @State private var markReadError: String?
    @State private var isMarkingRead = false

    private static let bodyLimit = 20000

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                actions
                if let markReadError {
                    Text(verbatim: ControlCharacterSanitizer.singleLine(markReadError))
                        .font(.callout)
                        .foregroundStyle(.red)
                }
                Divider()
                fields
                bodyText
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationTitle(item.identifier)
        .task(id: item.attention?.notificationIds) { coordinator.store.markSeen(item) }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: ControlCharacterSanitizer.singleLine(item.title))
                .font(.title2.weight(.semibold))
                .textSelection(.enabled)
            HStack(spacing: 8) {
                TaskSourceBadge(source: item.source)
                Text(verbatim: item.identifier)
                    .font(.callout.monospaced())
                    .textSelection(.enabled)
                if let status = item.checkStatus {
                    Label(status.accessibilityLabel, systemImage: status.symbolName)
                        .font(.callout)
                        .foregroundStyle(status.color)
                } else if item.isPullRequest {
                    Label("No checks reported", systemImage: "minus.circle")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var actions: some View {
        HStack {
            Button("Open in browser") { coordinator.openInBrowser(item) }
                .disabled(TaskLinkPolicy.browserUrl(item.url) == nil)
            if item.kind == .issue {
                Button("Start task") { coordinator.beginStart(item) }
                    .keyboardShortcut("s", modifiers: [])
                    .help(AppShortcut.startTask.tooltip)
            }
            if let title = item.source.markReadTitle, item.attention?.notificationIds.isEmpty == false {
                Button(title) { markRead() }
                    .disabled(isMarkingRead)
                    .help("Marks this issue's unread notifications as read in Linear")
            }
            Button("Copy link") { coordinator.copyLink(item) }
                .disabled(TaskLinkPolicy.browserUrl(item.url) == nil)
        }
    }

    private func markRead() {
        isMarkingRead = true
        markReadError = nil
        Task {
            markReadError = await coordinator.markRead(item)
            isMarkingRead = false
        }
    }

    private var fields: some View {
        Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 6) {
            field("Kind", item.kind.singularTitle)
            field("Source", item.source.displayName)
            field("Project", item.projectPath ?? "")
            field("State", item.state)
            field("Labels", item.labels.joined(separator: ", "))
            field("Link", item.url.absoluteString)
        }
    }

    @ViewBuilder
    private var bodyText: some View {
        let text = String(ControlCharacterSanitizer.sanitized(item.body).prefix(Self.bodyLimit))
        if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text("Description")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                Text(verbatim: text)
                    .textSelection(.enabled)
            }
        }
    }

    private func field(_ label: String, _ value: String) -> some View {
        GridRow {
            Text(label).foregroundStyle(.secondary)
            Text(verbatim: value.isEmpty ? "None" : ControlCharacterSanitizer.singleLine(value))
                .textSelection(.enabled)
                .font(.callout.monospaced())
        }
    }
}
