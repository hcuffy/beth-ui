import BethCore
import SwiftUI

struct InsightsView: View {
    let store: InsightStore
    let opener: TerminalOpener
    let settings: AppSettings
    @Bindable var appModel: AppModel
    @State private var pendingSend: PendingAsk?
    @State private var pendingInsightId: String?

    var body: some View {
        let overview = store.overview()
        VStack(spacing: 0) {
            InsightsHeaderView(overview: overview, isScanning: store.isScanning) { Task { await store.scanNow() } }
            Divider()
            content(overview)
        }
        .navigationTitle("Insights")
        .sheet(item: $pendingSend) { pending in
            InsightSendSheet(
                pending: pending, modelId: settings.modelId(for: .session),
                send: {
                    pendingSend = nil
                    opener.openClaudeInPlanMode(in: pending.directory, modelId: settings.modelId(for: .session), prompt: pending.prompt)
                },
                cancel: { pendingSend = nil })
        }
    }

    @ViewBuilder
    private func content(_ overview: InsightOverview) -> some View {
        switch overview.emptyState {
        case .noFolders:
            ContentUnavailableView {
                Label("No folders chosen yet", systemImage: "lightbulb")
            } description: {
                Text(
                    "Beth already reads AI sessions, global skills and apps. "
                        + "Add folders in Settings, Insights, to include git history and project skills."
                )
            } actions: {
                Button("Open Insights settings") {
                    appModel.settingsTab = .insights
                    appModel.selection = .settings
                }
            }
        case .nothingToSuggest:
            ContentUnavailableView("Nothing to suggest yet", systemImage: "lightbulb", description: Text("Scan again later as you work."))
        case nil:
            List(overview.rows) { row in
                InsightRowView(
                    row: row, sendToClaude: { beginSend(row.id) }, markDone: { store.markDone(id: row.id) },
                    dismiss: { store.dismiss(id: row.id) })
            }
        }
    }

    private func beginSend(_ id: String) {
        guard let insight = store.insights.first(where: { $0.id == id }), InsightPrompt.isAllowed(insight) else { return }
        pendingSend = PendingAsk(prompt: InsightPrompt.text(for: insight), directory: opener.askDirectory)
    }
}
