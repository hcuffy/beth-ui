import BethCore
import SwiftUI

struct InboxListView: View {
    let context: InboxContext
    @Bindable var appModel: AppModel
    @State private var timerCandidate: WorkItem?
    @State private var isConfirmingTimerStop = false
    @FocusState private var isFilterFocused: Bool

    var body: some View {
        let entries = context.filteredList.entries
        VStack(spacing: 0) {
            filterField
            InboxSourceNotice(
                line: context.status.noticeLine(isListEmpty: entries.isEmpty, filter: appModel.filters.inbox),
                openSettings: context.openAccountsSettings)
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
            InboxUndoBar(context: context)
            InboxShortcutBar(hasTimer: context.hasTimer, kind: shortcutKind(in: entries))
        }
        .navigationTitle("Inbox")
        .onAppear {
            context.tasks.store.viewerAppeared()
            context.slack.store.viewerAppeared()
            context.widgets.load()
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
        ForEach(context.widgets.inboxNotices(beside: [context.store.storageProblem, context.localTasks.storageProblem]).lines, id: \.self) {
            problem in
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
            TextField("Filter (/)", text: $appModel.filters.inbox)
                .textFieldStyle(.plain)
                .focused($isFilterFocused)
                .onKeyPress(.escape) {
                    appModel.filters.inbox = ""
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
        if appModel.filters.inbox.trimmingCharacters(in: .whitespaces).isEmpty {
            InboxEmptyView(status: context.status, openSettings: context.openAccountsSettings)
        } else {
            ContentUnavailableView.search(text: appModel.filters.inbox)
        }
    }

    private func shortcutKind(in entries: [InboxEntry]) -> InboxShortcutKind {
        selected(in: entries)?.reason == .focusPending ? .focusPending : .standard
    }

    private func list(_ entries: [InboxEntry]) -> some View {
        let sections = InboxSummary.sections(entries)
        let numbers = VoiceRows.numbers(for: sections.flatMap(\.entries).map(\.id))
        return List(selection: $appModel.selectedInboxId) {
            ForEach(sections) { section in
                Section(section.group.title) {
                    ForEach(section.entries) { entry in
                        InboxRowView(entry: entry, isSeen: context.isSeen(entry))
                            .voiceRowNumber(numbers[entry.id])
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
            Button("I replied elsewhere, dismiss (E)") { context.apply(.done, to: entry) }
            Button("I'll get to it later") { context.focus.store.deferReminder() }
        } else {
            Button("Done (E)") { context.apply(.done, to: entry) }
            Button("Snooze 1 hour (H)") { context.apply(.snoozeOneHour, to: entry) }
            Button("Snooze until tomorrow") { context.apply(.snoozeTomorrow, to: entry) }
        }
        if context.canCopyLink(entry) {
            Button("Copy link") { context.copyLink(entry) }
        }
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
        if let command = InboxCommand(key: press.characters) {
            return context.run(command) == nil ? .ignored : .handled
        }
        if press.characters == "s" || press.characters == "t" {
            guard let entry = selected(in: entries) else { return .ignored }
            return perform(press.characters, on: entry)
        }
        guard press.key == .return else { return .ignored }
        return context.run(.open) == nil ? .ignored : .handled
    }

    private func perform(_ key: String, on entry: InboxEntry) -> KeyPress.Result {
        guard InboxKeyPolicy.allows(key: key, for: entry.reason) else { return .ignored }
        guard key == "s" else { return toggleTimer(for: entry) }
        guard let item = context.workItem(of: entry) else { return .ignored }
        context.tasks.beginStart(item)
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
