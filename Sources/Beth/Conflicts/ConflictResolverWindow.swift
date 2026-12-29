import BethCore
import SwiftUI

@MainActor
struct ConflictWindowDependencies {
    let projectsStore: ProjectsStore
    let settings: AppSettings
    let gitActions: GitActionsStore
}

struct ConflictResolverWindow: View {
    @State private var model: ConflictResolverModel
    @State private var isConfirmingApply = false
    private let gitActions: GitActionsStore
    private let path: String

    init(request: ConflictWindowRequest, dependencies: ConflictWindowDependencies) {
        let store = dependencies.projectsStore
        let path = request.repositoryPath
        self.path = path
        gitActions = dependencies.gitActions
        let environment = ConflictResolverEnvironment(
            service: ConflictResolverService(actions: dependencies.gitActions.service, queries: dependencies.gitActions.queries),
            settings: dependencies.settings,
            aiService: AIResolveService(),
            repositoryProvider: { store.repositories.first { $0.path == path } },
            onChanged: { await store.refreshRepository(at: $0) }
        )
        _model = State(initialValue: ConflictResolverModel(repositoryPath: path, environment: environment))
    }

    var body: some View {
        HStack(spacing: 0) {
            ConflictSidebarView(model: model)
                .frame(width: 240)
            Divider()
            VStack(spacing: 0) {
                editor
                Divider()
                ConflictBottomBar(model: model, isConfirmingApply: $isConfirmingApply)
            }
        }
        .frame(minWidth: 1100, minHeight: 700)
        .navigationTitle("Resolve Conflicts")
        .toolbar { ConflictToolbarContent(model: model) }
        .task { await model.load() }
        .onChange(of: gitActions.conflictRequests[path]) { Task { await model.reload() } }
        .onChange(of: gitActions.runningPath) { previous, _ in
            if previous == path { Task { await model.reload() } }
        }
        .alert(
            "Send to Claude?",
            isPresented: Binding(get: { model.aiConfirmation != nil }, set: { if !$0 { model.cancelAiConfirmation() } })
        ) {
            Button("Cancel", role: .cancel) { model.cancelAiConfirmation() }
            Button("Send to Claude") { model.confirmAiResolve() }
        } message: {
            Text(model.aiConfirmation?.message ?? "")
        }
        .sheet(isPresented: $isConfirmingApply) {
            ConflictApplyConfirmSheet(model: model, warning: applyWarning, isPresented: $isConfirmingApply)
        }
    }

    @ViewBuilder
    private var editor: some View {
        if model.isLoading {
            ProgressView("Reading conflicts")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let refusal = model.refusal {
            ContentUnavailableView("Conflicts not read", systemImage: "lock", description: Text(refusal))
        } else if model.entries.isEmpty {
            ContentUnavailableView("No conflicted files", systemImage: "checkmark.circle", description: Text("Everything is resolved."))
        } else if let document = model.document, !document.isMergeable {
            ConflictWholeFileView(model: model, document: document)
        } else {
            ConflictColumnsView(model: model)
        }
    }

    private var applyWarning: String {
        var parts: [String] = []
        if model.unresolvedCount > 0 {
            parts.append("\(model.unresolvedCount) conflict(s) are still open and keep the base text.")
        }
        if model.resultHasMarkers {
            parts.append("The result still contains conflict markers (<<<<<<<, =======, >>>>>>>).")
        }
        return parts.joined(separator: " ")
    }
}

struct ConflictSidebarView: View {
    @Bindable var model: ConflictResolverModel

    var body: some View {
        List(selection: Binding(get: { model.selectedPath }, set: { if let path = $0 { model.select(path) } })) {
            Section("Conflicted files") {
                ForEach(model.entries) { entry in
                    HStack(spacing: 6) {
                        Image(systemName: symbol(for: entry.status))
                            .foregroundStyle(color(for: entry.status))
                            .accessibilityLabel(label(for: entry.status))
                        VStack(alignment: .leading, spacing: 0) {
                            Text((entry.id as NSString).lastPathComponent)
                                .lineLimit(1)
                            Text(label(for: entry.status))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .tooltip(entry.id)
                    .tag(entry.id)
                }
            }
        }
    }

    private func symbol(for status: ConflictFileStatus) -> String {
        switch status {
        case .unresolved: "exclamationmark.triangle.fill"
        case .resolved: "checkmark.circle.fill"
        case .binary: "doc.zipper"
        }
    }

    private func color(for status: ConflictFileStatus) -> Color {
        switch status {
        case .unresolved: .red
        case .resolved: .green
        case .binary: .orange
        }
    }

    private func label(for status: ConflictFileStatus) -> String {
        switch status {
        case .unresolved: "unresolved"
        case .resolved: "resolved"
        case .binary: "binary / whole file"
        }
    }
}

struct ConflictBottomBar: View {
    let model: ConflictResolverModel
    @Binding var isConfirmingApply: Bool

    var body: some View {
        HStack(spacing: 12) {
            statusLine
            Spacer()
            if model.canFinish, let operation = model.operation {
                Button("Continue \(operation.commandName)") { Task { await model.finishOperation() } }
                    .buttonStyle(.borderedProminent)
                    .disabled(model.isWorking)
            }
            if model.document?.isMergeable == true, model.selectedEntry?.isResolved == false {
                Button("Apply") {
                    if model.needsApplyConfirmation || model.unresolvedCount > 0 || model.resultHasMarkers {
                        isConfirmingApply = true
                    } else {
                        Task { await model.applyCurrentFile() }
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(!model.canApply)
                .tooltip("Write the result and stage the file")
            }
        }
        .padding(10)
    }

    @ViewBuilder
    private var statusLine: some View {
        if model.isWorking {
            ProgressView()
                .controlSize(.small)
        }
        if case .failed(let message) = model.aiState {
            Label(message, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.red)
                .font(.callout)
                .lineLimit(2)
        } else if let outcome = model.statusMessage {
            switch outcome {
            case .succeeded(let message):
                Label(message.split(whereSeparator: \.isNewline).last.map(String.init) ?? "Done", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                    .font(.callout)
                    .lineLimit(1)
            case .failed(let failure):
                Label(failure.message, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.red)
                    .font(.callout)
                    .lineLimit(2)
                    .textSelection(.enabled)
            case .refused(let message):
                Label(message, systemImage: "lock.fill")
                    .foregroundStyle(.orange)
                    .font(.callout)
            }
        }
    }
}
