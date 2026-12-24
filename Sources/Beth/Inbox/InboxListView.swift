import BethCore
import SwiftUI

struct InboxListView: View {
    let context: InboxContext
    @Bindable var appModel: AppModel
    @State private var filterText = ""
    @State private var timerCandidate: WorkItem?
    @State private var isConfirmingTimerStop = false
    @FocusState private var isFilterFocused: Bool

    var body: some View {
        let entries = InboxFilter.filtered(context.entries, matching: filterText)
        VStack(spacing: 0) {
            filterField
            InboxSourceNotice(status: context.status, openSettings: context.openAccountsSettings)
            storageNotices
            McpPinnedSection(widgets: context.widgets, appModel: appModel)
            Group {
                if entries.isEmpty {
                    emptyState
                } else {
                    list(entries)
                }
            }
            .frame(maxHeight: .infinity)
            InboxShortcutBar(hasTimer: context.hasTimer, kind: shortcutKind(in: entries))
        }
        .navigationTitle("Inbox")
        .onAppear {
            context.tasks.store.viewerAppeared()
            context.slack.store.viewerAppeared()
            context.widgets.viewerAppeared(.inbox)
        }
        .onDisappear {
            context.tasks.store.viewerDisappeared()
            context.slack.store.viewerDisappeared()
            context.widgets.viewerDisappeared(.inbox)
        }
        .onChange(of: context.tasks.store.lastRefresh, initial: true) { context.observeIssues() }
        .onChange(of: appModel.selectedInboxId) { _, id in context.select(id: id) }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    context.markAllRead()
                } label: {
                    Label("Mark all as read", systemImage: "checkmark.circle")
                }
                .disabled(context.countedEntries.isEmpty)
                .tooltip("Mark every Inbox item as read")
            }
        }
        .confirmationDialog(timerTitle, isPresented: isConfirmingTimer, presenting: timerCandidate) { item in
            Button("Start timer") { context.startTimer(for: item) }
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog("Stop the timer?", isPresented: $isConfirmingTimerStop) {
            Button("Stop timer", role: .destructive) { context.stopTimer() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(verbatim: stopMessage)
        }
    }

    private var storageNotices: some View {
        ForEach([context.store.storageProblem, context.localTasks.storageProblem].compactMap(\.self), id: \.self) { problem in
            Label(problem, systemImage: "exclamationmark.triangle.fill")
                .font(.callout)
                .textSelection(.enabled)
                .padding(.horizontal, 8)
        }
    }

    private var filterField: some View {
        HStack(spacing: 6) {
            Image(systemName: "line.3.horizontal.decrease")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            TextField("Filter (/)", text: $filterText)
                .textFieldStyle(.plain)
                .focused($isFilterFocused)
                .onKeyPress(.escape) {
                    filterText = ""
                    isFilterFocused = false
                    return .handled
                }
        }
        .padding(8)
        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 8))
        .padding(8)
    }

    @ViewBuilder
    private var emptyState: some View {
        if filterText.trimmingCharacters(in: .whitespaces).isEmpty {
            InboxEmptyView(status: context.status, openSettings: context.openAccountsSettings)
        } else {
            ContentUnavailableView.search(text: filterText)
        }
    }

    private func shortcutKind(in entries: [InboxEntry]) -> InboxShortcutKind {
        selected(in: entries)?.reason == .focusPending ? .focusPending : .standard
    }

    private func list(_ entries: [InboxEntry]) -> some View {
        List(selection: $appModel.selectedInboxId) {
            ForEach(InboxSummary.sections(entries)) { section in
                Section(section.group.title) {
                    ForEach(section.entries) { entry in
                        InboxRowView(entry: entry, isSeen: context.isSeen(entry))
                            .tag(entry.id)
                            .contextMenu { menu(for: entry, in: entries) }
                    }
                }
            }
        }
        .onKeyPress(phases: .down) { press in
            handle(press, in: entries)
        }
    }

    @ViewBuilder
    private func menu(for entry: InboxEntry, in entries: [InboxEntry]) -> some View {
        Button("\(InboxPrimaryAction(entry).title) (↵)") { context.open(entry) }
        Button("Show in section (⌘↵)") { context.showInSection(entry) }
        if let item = context.workItem(of: entry) {
            if InboxPrimaryAction(entry) == .start {
                Button("Open in browser") { context.openInBrowser(item, from: entry) }
            } else {
                Button("Start task (S)") { context.tasks.beginStart(item) }
            }
            if context.hasTimer {
                Button("Start timer (T)") { timerCandidate = item }
            }
        }
        Divider()
        if entry.reason == .focusPending {
            Button("I replied elsewhere, dismiss (E)") { triage(entry, in: entries) { context.markDone(entry) } }
            Button("I'll get to it later") { context.focus.store.deferReminder() }
        } else {
            Button("Done (E)") { triage(entry, in: entries) { context.markDone(entry) } }
            Button("Snooze 1 hour (H)") { triage(entry, in: entries) { context.store.snooze(entry, until: InboxSnooze.oneHour(from: Date())) } }
            Button("Snooze until tomorrow") {
                triage(entry, in: entries) {
                    context.store.snooze(entry, until: InboxSnooze.tomorrowMorning(from: Date(), calendar: .current))
                }
            }
        }
        if context.canCopyLink(entry) {
            Button("Copy link") { context.copyLink(entry) }
        }
    }

    private func triage(_ entry: InboxEntry, in entries: [InboxEntry], action: () -> Void) {
        let ordered = InboxSummary.sections(entries).flatMap(\.entries)
        if appModel.selectedInboxId == entry.id, let index = ordered.firstIndex(where: { $0.id == entry.id }) {
            let remaining = ordered.filter { $0.id != entry.id }
            appModel.selectedInboxId = remaining.isEmpty ? nil : remaining[min(index, remaining.count - 1)].id
        }
        action()
    }

    private func handle(_ press: KeyPress, in entries: [InboxEntry]) -> KeyPress.Result {
        if press.key == .return, press.modifiers == .command, let entry = selected(in: entries) {
            context.showInSection(entry)
            return .handled
        }
        guard press.modifiers.isEmpty || press.modifiers == .shift else { return .ignored }
        if press.characters == "/" {
            isFilterFocused = true
            return .handled
        }
        guard press.modifiers.isEmpty else { return .ignored }
        switch press.characters {
        case "j", "k":
            appModel.selectedInboxId = InboxSummary.adjacentId(in: entries, from: appModel.selectedInboxId, offset: press.characters == "j" ? 1 : -1)
            return .handled
        case "e", "h", "s", "t":
            guard let entry = selected(in: entries) else { return .ignored }
            return perform(press.characters, on: entry, in: entries)
        default:
            break
        }
        guard press.key == .return, let entry = selected(in: entries) else { return .ignored }
        context.open(entry)
        return .handled
    }

    private func perform(_ key: String, on entry: InboxEntry, in entries: [InboxEntry]) -> KeyPress.Result {
        guard InboxKeyPolicy.allows(key: key, for: entry.reason) else { return .ignored }
        switch key {
        case "e":
            triage(entry, in: entries) { context.markDone(entry) }
        case "h":
            triage(entry, in: entries) { context.store.snooze(entry, until: InboxSnooze.oneHour(from: Date())) }
        case "s":
            guard let item = context.workItem(of: entry) else { return .ignored }
            context.tasks.beginStart(item)
        default:
            return toggleTimer(for: entry)
        }
        return .handled
    }

    private func toggleTimer(for entry: InboxEntry) -> KeyPress.Result {
        switch InboxKeyPolicy.timerAction(hasTimerAccount: context.hasTimer, isTimerRunning: context.tmetric.timer != nil) {
        case .ignore:
            return .ignored
        case .confirmStop:
            isConfirmingTimerStop = true
        case .confirmStart:
            guard let item = context.workItem(of: entry) else { return .ignored }
            timerCandidate = item
        }
        return .handled
    }

    private var stopMessage: String {
        let name = ControlCharacterSanitizer.singleLine(context.tmetric.timer?.taskName ?? "").trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? "The running timer will stop." : "The timer for \"\(name)\" will stop."
    }

    private var isConfirmingTimer: Binding<Bool> {
        Binding(get: { timerCandidate != nil }, set: { if !$0 { timerCandidate = nil } })
    }

    private var timerTitle: String {
        guard let item = timerCandidate else { return "Start timer?" }
        return "Start the TMetric timer for \(ControlCharacterSanitizer.singleLine("\(item.identifier) \(item.title)"))?"
    }

    private func selected(in entries: [InboxEntry]) -> InboxEntry? {
        entries.first { $0.id == appModel.selectedInboxId }
    }
}
