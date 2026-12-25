import BethCore
import SwiftUI

struct TasksListView: View {
    let coordinator: TasksCoordinator
    @Bindable var appModel: AppModel

    private var store: TasksStore { coordinator.store }
    private var taskSettings: TaskSettings { coordinator.settings.tasks }

    private var arrangement: TaskArrangement {
        TaskArrangement(sort: taskSettings.sort, isReversed: taskSettings.isSortReversed, rules: taskSettings.labelRules)
    }

    var body: some View {
        VStack(spacing: 0) {
            headerRow
            scopePicker
            TaskSourceStatusView(states: store.sourceStates, settings: coordinator.settings) {
                ActivationPolicy.bringToFront()
                appModel.settingsTab = .accounts
                appModel.selection = .settings
            }
            truncationHint
            content
        }
        .navigationTitle("Tasks")
        .onAppear { store.viewerAppeared() }
        .onDisappear { store.viewerDisappeared() }
    }

    @ViewBuilder
    private var truncationHint: some View {
        let truncated = TaskSource.allCases.compactMap { source in store.truncatedCounts[source].map { (source, $0) } }
        if !truncated.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(truncated, id: \.0) { source, count in
                    Text("Showing the first \(count) tasks from \(source.displayName).")
                }
            }
            .font(.callout)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.bottom, 8)
        }
    }

    private var headerRow: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("Search tasks", text: $appModel.filters.tasks)
                    .textFieldStyle(.plain)
            }
            .padding(8)
            .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 8))
            TaskFilterMenu(filter: $appModel.taskFilter, items: store.items, rules: taskSettings.labelRules)
            TaskSortMenu(settings: taskSettings)
            if store.isRefreshing {
                ProgressView().controlSize(.small)
            }
            Button {
                Task { await store.refresh() }
            } label: {
                Image(systemName: "arrow.clockwise")
            }
            .tooltip(AppShortcut.refreshTasks.tooltip)
            .accessibilityLabel("Refresh tasks")
            .keyboardShortcut("r", modifiers: .command)
            .disabled(store.isRefreshing)
        }
        .padding(8)
    }

    private var scopePicker: some View {
        let waiting = TaskListCounts(store.items).waitingForMerge
        return Picker("Show", selection: $appModel.tasksScope) {
            Text("All").tag(TaskScope.all)
            Text("Waiting for my merge (\(waiting))").tag(TaskScope.waitingForMerge)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .padding(.horizontal, 8)
        .padding(.bottom, 4)
    }

    @ViewBuilder
    private var content: some View {
        let found = appModel.tasksScope.apply(to: store.filtered(matching: appModel.filters.tasks))
        let matching = appModel.taskFilter.apply(to: found, rules: taskSettings.labelRules)
        if matching.isEmpty && !found.isEmpty {
            filteredOutState
        } else if matching.isEmpty {
            emptyState
        } else {
            let sections = arrangement.sections(of: matching, isHighlighted: store.needsAttention)
            List(selection: $appModel.selectedTaskId) {
                ForEach(sections) { section in
                    Section(section.title) {
                        ForEach(section.items) { item in
                            TaskRowView(item: item, rules: taskSettings.labelRules, isHighlighted: store.needsAttention(item))
                                .tag(item.id)
                        }
                    }
                }
            }
            .onKeyPress(phases: .down) { press in
                handle(press, in: sections)
            }
        }
    }

    private var filteredOutState: some View {
        ContentUnavailableView {
            Label("No tasks match the filters", systemImage: "line.3.horizontal.decrease.circle")
        } actions: {
            Button("Clear filters") { appModel.taskFilter = TaskFilter() }
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        if !appModel.filters.tasks.trimmingCharacters(in: .whitespaces).isEmpty {
            ContentUnavailableView.search(text: appModel.filters.tasks)
        } else if store.isRefreshing && store.lastRefresh == nil {
            ProgressView("Loading tasks")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if appModel.tasksScope == .waitingForMerge {
            ContentUnavailableView(
                TaskScope.waitingForMerge.emptyTitle, systemImage: "checkmark.circle",
                description: Text(TaskScope.waitingForMerge.emptyDescription))
        } else {
            ContentUnavailableView(
                SidebarSection.tasks.emptyTitle, systemImage: SidebarSection.tasks.symbolName,
                description: Text(SidebarSection.tasks.emptyDescription))
        }
    }

    private func handle(_ press: KeyPress, in sections: [TaskSection]) -> KeyPress.Result {
        guard press.modifiers.isEmpty else { return .ignored }
        let items = sections.flatMap(\.items)
        switch press.characters {
        case "j", "k":
            appModel.selectedTaskId = TaskArrangement.adjacentId(
                in: sections, from: appModel.selectedTaskId, offset: press.characters == "j" ? 1 : -1)
            return .handled
        case "s":
            guard let item = items.first(where: { $0.id == appModel.selectedTaskId }) else { return .ignored }
            coordinator.beginStart(item)
            return .handled
        default:
            break
        }
        guard press.key == .return else { return .ignored }
        appModel.selectedTaskId = appModel.selectedTaskId ?? items.first?.id
        return .handled
    }
}
