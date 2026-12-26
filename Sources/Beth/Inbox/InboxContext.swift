import AppKit
import BethCore
import Foundation

@MainActor
struct InboxContext {
    let appModel: AppModel
    let store: InboxStore
    let agents: AgentCoordinator
    let tasks: TasksCoordinator
    let slack: SlackCoordinator
    let focus: FocusCoordinator
    let tmetric: TMetricStore
    let widgets: McpWidgetsStore
    let localTasks: LocalTasksStore

    var entries: [InboxEntry] {
        let items = tasks.store.items
        let sources = InboxSources(
            agents: agents.sessionsStore.attentionSessions, workItems: items, slackItems: slack.store.latestItems,
            newIssueIds: store.newIssueIds(in: items),
            localTasks: localTasks.tasks,
            unreadAttentionIds: Set(items.filter(tasks.store.needsAttention).map(\.id)),
            focusPending: focus.store.pendingEntries)
        return store.visible(InboxBuilder.entries(sources))
    }

    var countedEntries: [InboxEntry] { tasks.settings.alerts.counted(store.unseen(entries)) }

    var reader: InboxReader { InboxReader(inbox: store, tasks: tasks.store, slack: slack.store) }

    func isSeen(_ entry: InboxEntry) -> Bool {
        store.isSeen(entry)
    }

    func select(id: String?) {
        reader.select(id: id, in: entries)
    }

    func markAllRead() {
        let unseen = store.unseen(entries)
        let reader = reader
        Task { await reader.markAllRead(unseen) }
    }

    var hasTimer: Bool { tmetric.linkedAccount != nil }

    var status: InboxStatus { InboxStatus.make(taskStates: tasks.store.sourceStates, slackState: slack.store.state) }

    func openAccountsSettings() {
        appModel.settingsTab = .accounts
        appModel.selection = .settings
        ActivationPolicy.bringToFront()
    }

    func observeIssues() {
        let loaded = Set(
            tasks.store.sourceStates.compactMap { source, state -> TaskSource? in
                if case .loaded = state { source } else { nil }
            })
        store.observe(InboxIssueObservation(issues: tasks.store.items, loadedSources: loaded))
    }

    func showInSection(_ entry: InboxEntry) {
        markOpened(entry)
        switch entry.content {
        case .agent(let snapshot): agents.showInBeth(sessionId: snapshot.id)
        case .workItem(let item): tasks.showInBeth(itemId: item.id)
        case .slack(let item): slack.showInBeth(itemId: item.id)
        case .focusPending(let pending): focus.showInBeth(pending)
        case .localTask: appModel.selectedInboxId = entry.id
        }
    }

    func workItem(of entry: InboxEntry) -> WorkItem? {
        if case .workItem(let item) = entry.content { return item }
        return nil
    }

    func startTimer(for item: WorkItem) {
        let note = TimerNote.make(for: item)
        Task { await tmetric.startTimer(note: note) }
    }

    func stopTimer() {
        Task { await tmetric.stopTimer() }
    }

    func entry(id: String?) -> InboxEntry? {
        guard let id else { return nil }
        return entries.first { $0.id == id }
    }

    func open(_ entry: InboxEntry) {
        markOpened(entry)
        switch entry.content {
        case .agent(let snapshot): agents.activate(snapshot)
        case .workItem(let item):
            if InboxPrimaryAction(entry) == .start {
                tasks.beginStart(item)
            } else {
                tasks.openInBrowser(item)
            }
        case .slack(let item): slack.openInSlack(item)
        case .focusPending(let pending): focus.openInSlack(pending)
        case .localTask: appModel.selectedInboxId = entry.id
        }
    }

    func openInBrowser(_ item: WorkItem, from entry: InboxEntry) {
        markOpened(entry)
        tasks.openInBrowser(item)
    }

    private func markOpened(_ entry: InboxEntry) {
        let reader = reader
        Task { await reader.open(entry) }
    }

    func copyLink(_ entry: InboxEntry) {
        switch entry.content {
        case .agent, .localTask, .focusPending: break
        case .workItem(let item): tasks.copyLink(item)
        case .slack(let item): slack.copyLink(item)
        }
    }

    func canCopyLink(_ entry: InboxEntry) -> Bool {
        switch entry.content {
        case .agent, .localTask, .focusPending: false
        case .workItem, .slack: true
        }
    }

    var filteredList: InboxList {
        InboxList(entries: InboxFilter.filtered(entries, matching: appModel.filters.inbox), selectedId: appModel.selectedInboxId)
    }

    var lastAction: LastActionUndo { VoiceCoordinator.shared.confirmations.lastAction }

    func undoTriage() {
        guard let selectedId = lastAction.undoTriage()?.selectedId else { return }
        appModel.selectedInboxId = selectedId
    }

    private var commands: InboxCommandRunner {
        var dependencies = InboxCommandRunner.Dependencies(
            inbox: store, localTasks: localTasks, open: { open($0) }, dismissFocus: { focus.store.dismiss($0) })
        dependencies.lastAction = lastAction
        return InboxCommandRunner(dependencies)
    }

    @discardableResult
    func run(_ command: InboxCommand) -> InboxCommandOutcome? {
        let outcome = commands.run(command, in: filteredList)
        select(outcome)
        return outcome
    }

    func apply(_ command: InboxCommand, to entry: InboxEntry) {
        select(commands.apply(command, to: entry, in: filteredList))
    }

    private func select(_ outcome: InboxCommandOutcome?) {
        if let outcome, appModel.selectedInboxId != outcome.selectedId { appModel.selectedInboxId = outcome.selectedId }
    }

    func markDone(_ entry: InboxEntry) {
        _ = commands.apply(.done, to: entry, in: filteredList)
    }

    func openInboxSection(openWindow: () -> Void) {
        appModel.selection = .inbox
        openWindow()
        ActivationPolicy.bringToFront()
    }
}
