import BethCore
import SwiftUI

struct TaskDetailView: View {
    let item: WorkItem
    let coordinator: TasksCoordinator
    var marksSeenOnAppear = true
    @State private var markReadError: String?
    @State private var isMarkingRead = false
    @State private var tab = TaskDetailTab.details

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
                if availableTabs.count > 1 {
                    Picker("Section", selection: $tab) {
                        ForEach(availableTabs, id: \.self) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }
                tabContent
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationTitle(item.identifier)
        .task(id: item.attention?.notificationIds) {
            if marksSeenOnAppear { coordinator.store.markSeen(item) }
        }
        .task {
            if item.isEditable { await coordinator.editor(for: item).load() }
        }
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
                .tooltip("Open this item on \(item.source.displayName)")
                .disabled(TaskLinkPolicy.browserUrl(item.url) == nil)
            if item.kind == .issue {
                Button("Start task") { coordinator.beginStart(item) }
                    .tooltip("Start work on this issue. In the list, press S.")
            }
            if let title = item.source.markReadTitle, item.attention?.notificationIds.isEmpty == false {
                Button(title) { markRead() }
                    .disabled(isMarkingRead)
                    .tooltip("Marks this issue's unread notifications as read in Linear")
            }
            if item.isEditable {
                TaskStatusMenu(item: item, editor: coordinator.editor(for: item))
            }
            Button("Copy link") { coordinator.copyLink(item) }
                .tooltip("Copy the link to the clipboard")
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
            GridRow {
                Text("Labels").foregroundStyle(.secondary)
                let chips = LabelChips.chips(for: item, rules: coordinator.settings.tasks.labelRules)
                if chips.isEmpty {
                    Text("None").font(.callout.monospaced())
                } else {
                    LabelChipsView(chips: chips)
                }
            }
            field("Link", item.url.absoluteString)
        }
    }

    @ViewBuilder
    private var tabContent: some View {
        let editor = coordinator.editor(for: item)
        if let error = editor.errorMessage {
            Text(verbatim: ControlCharacterSanitizer.singleLine(error))
                .font(.callout)
                .foregroundStyle(.red)
        }
        if editor.isWorking {
            ProgressView().controlSize(.small)
        }
        switch visibleTab {
        case .details:
            fields
            TaskDetailsTab(item: item, editor: editor)
        case .comments:
            TaskCommentsView(item: item, editor: editor)
        case .assistant:
            TaskAssistantView(
                context: editor.details.map { TaskAssistantContext(item: item, details: $0) }, assistant: coordinator.assistant(for: item),
                modelId: coordinator.settings.modelId(for: .background)
            ) { text in
                editor.commentDraft = text
                tab = .comments
            }
        }
    }

    private var availableTabs: [TaskDetailTab] {
        guard item.isEditable else { return [.details] }
        return coordinator.settings.tasks.isAssistantEnabled ? TaskDetailTab.allCases : [.details, .comments]
    }

    private var visibleTab: TaskDetailTab {
        availableTabs.contains(tab) ? tab : .details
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

private enum TaskDetailTab: CaseIterable {
    case details
    case comments
    case assistant

    var title: String {
        switch self {
        case .details: "Details"
        case .comments: "Comments"
        case .assistant: "Ask Claude"
        }
    }
}
