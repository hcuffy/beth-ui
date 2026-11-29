import BethCore
import SwiftUI

struct TasksListView: View {
    let coordinator: TasksCoordinator
    @Bindable var appModel: AppModel
    @State private var searchText = ""

    private var store: TasksStore { coordinator.store }

    var body: some View {
        VStack(spacing: 0) {
            headerRow
            scopePicker
            TaskSourceStatusView(states: store.sourceStates, settings: coordinator.settings) {
                ActivationPolicy.bringToFront()
                appModel.selection = .settings
            }
            content
        }
        .navigationTitle("Tasks")
        .onAppear { store.viewerAppeared() }
        .onDisappear { store.viewerDisappeared() }
    }

    private var headerRow: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("Search tasks", text: $searchText)
                    .textFieldStyle(.plain)
            }
            .padding(8)
            .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 8))
            if store.isRefreshing {
                ProgressView().controlSize(.small)
            }
            Button {
                Task { await store.refresh() }
            } label: {
                Image(systemName: "arrow.clockwise")
            }
            .help(AppShortcut.refreshTasks.tooltip)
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
        let matching = appModel.tasksScope.apply(to: store.filtered(matching: searchText))
        if matching.isEmpty {
            emptyState
        } else {
            List(selection: $appModel.selectedTaskId) {
                ForEach(TaskListGrouping.groups(matching)) { group in
                    Section(group.title) {
                        ForEach(group.items) { item in
                            TaskRowView(item: item, isHighlighted: store.needsAttention(item))
                                .tag(item.id)
                        }
                    }
                }
            }
            .onKeyPress(phases: .down) { press in
                handle(press, in: matching)
            }
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        if !searchText.trimmingCharacters(in: .whitespaces).isEmpty {
            ContentUnavailableView.search(text: searchText)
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

    private func handle(_ press: KeyPress, in items: [WorkItem]) -> KeyPress.Result {
        guard press.modifiers.isEmpty else { return .ignored }
        switch press.characters {
        case "j", "k":
            appModel.selectedTaskId = TaskListGrouping.adjacentId(in: items, from: appModel.selectedTaskId, offset: press.characters == "j" ? 1 : -1)
            return .handled
        case "s":
            guard let item = items.first(where: { $0.id == appModel.selectedTaskId }) else { return .ignored }
            coordinator.beginStart(item)
            return .handled
        default:
            break
        }
        guard press.key == .return else { return .ignored }
        appModel.selectedTaskId = appModel.selectedTaskId ?? TaskListGrouping.orderedItems(items).first?.id
        return .handled
    }
}
