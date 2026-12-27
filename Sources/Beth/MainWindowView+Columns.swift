import BethCore
import SwiftUI

extension MainWindowView {
    var mcpServices: McpRunnerServices {
        McpRunnerServices(store: mcpStore, widgets: mcpWidgets, opener: opener, settings: settings, appModel: appModel)
    }

    var pluginsServices: PluginsServices {
        PluginsServices(store: pluginsStore, opener: opener, settings: settings, appModel: appModel)
    }

    var visibleSections: [SidebarSection] {
        SidebarSection.visible(with: connectionStatus.services)
    }

    var splitView: some View {
        splitLayout
            .onChange(of: appModel.selection.usesSinglePane) {
                guard sidebarFocusToRestore else { return }
                sidebarFocusToRestore = false
                Task { @MainActor in isSidebarFocused = true }
            }
    }

    @ViewBuilder
    private var splitLayout: some View {
        if appModel.selection.usesSinglePane {
            NavigationSplitView(columnVisibility: $columnVisibility) {
                sidebar
            } detail: {
                singlePane
            }
        } else {
            NavigationSplitView(columnVisibility: $columnVisibility) {
                sidebar
            } content: {
                listColumn
            } detail: {
                detail
            }
        }
    }

    private var sidebarSelection: Binding<SidebarSection> {
        Binding(
            get: { appModel.selection },
            set: { section in
                sidebarFocusToRestore = isSidebarFocused
                appModel.selection = section
            })
    }

    private var sidebar: some View {
        List(visibleSections, selection: sidebarSelection) { section in
            Label(section.title, systemImage: section.symbolName)
                .badge(settings.alerts.isShown(section.alertArea) ? badgeCount(for: section) : 0)
                .modifier(SectionAlertMenu(section: section, alerts: settings.alerts))
                .tooltip(section.summary)
                .tag(section)
        }
        .focused($isSidebarFocused)
        .navigationSplitViewColumnWidth(min: 180, ideal: 210, max: 280)
    }

    @ViewBuilder
    private var singlePane: some View {
        switch appModel.selection {
        case .insights:
            InsightsView(store: settingsServices.insightStore, opener: opener, settings: settings, appModel: appModel)
        default:
            TimeSectionView(store: tmetricStore)
        }
    }

    @ViewBuilder
    private var listColumn: some View {
        switch appModel.selection {
        case .inbox:
            InboxListView(context: inboxContext, appModel: appModel)
                .navigationSplitViewColumnWidth(min: 320, ideal: 400, max: 560)
        case .projects:
            ProjectsListView(projectsStore: projectsStore, ignoredProjects: settings.ignoredProjects, appModel: appModel)
                .navigationSplitViewColumnWidth(min: 260, ideal: 320, max: 440)
        case .plugins:
            PluginsListView(services: pluginsServices, appModel: appModel)
                .navigationSplitViewColumnWidth(min: 300, ideal: 380, max: 520)
        case .agents:
            AgentsListView(coordinator: coordinator, appModel: appModel)
                .navigationSplitViewColumnWidth(min: 300, ideal: 380, max: 520)
        case .calendar:
            CalendarListView(store: calendarCoordinator.store, settings: settings, appModel: appModel, coordinator: calendarCoordinator)
                .navigationSplitViewColumnWidth(min: 300, ideal: 380, max: 520)
        case .tasks:
            TasksListView(coordinator: tasksCoordinator, appModel: appModel)
                .navigationSplitViewColumnWidth(min: 320, ideal: 400, max: 560)
        case .slack:
            SlackListView(coordinator: slackCoordinator, appModel: appModel)
                .navigationSplitViewColumnWidth(min: 320, ideal: 400, max: 560)
        case .mcp:
            McpListView(services: mcpServices, appModel: appModel)
                .navigationSplitViewColumnWidth(min: 320, ideal: 400, max: 560)
        case .settings:
            SettingsTabListView(appModel: appModel)
                .navigationSplitViewColumnWidth(min: 180, ideal: 220, max: 280)
        case .time, .insights:
            EmptyView()
        }
    }

    @ViewBuilder
    private var detail: some View {
        switch appModel.selection {
        case .settings:
            SettingsDetailView(services: settingsServices, tab: appModel.settingsTab)
        case .inbox:
            if let entry = inboxContext.entry(id: appModel.selectedInboxId) {
                InboxDetailView(entry: entry, context: inboxContext)
            } else {
                emptyDetail
            }
        case .projects:
            if let repository = selectedRepository {
                ProjectDetailView(
                    repository: repository, opener: opener, modelId: settings.modelId(for: .session),
                    approval: approvalActions(for: repository))
            } else {
                emptyDetail
            }
        case .agents:
            if let snapshot = coordinator.sessionsStore.snapshot(id: appModel.selectedSessionId ?? "") {
                AgentDetailView(snapshot: snapshot, coordinator: coordinator, opening: appModel.searchOpening(for: snapshot.id))
            } else {
                emptyDetail
            }
        case .calendar:
            if let event = calendarCoordinator.store.event(id: appModel.selectedMeetingId ?? "") {
                CalendarDetailView(event: event, formatter: calendarCoordinator.store.formatter, coordinator: calendarCoordinator)
            } else {
                emptyDetail
            }
        case .tasks:
            if let item = tasksCoordinator.store.items.first(where: { $0.id == appModel.selectedTaskId }) {
                TaskDetailView(item: item, coordinator: tasksCoordinator).id(item.id)
            } else {
                emptyDetail
            }
        case .slack:
            if let item = slackCoordinator.store.item(id: appModel.selectedSlackId) {
                SlackDetailView(item: item, coordinator: slackCoordinator)
            } else {
                emptyDetail
            }
        case .plugins:
            pluginDetail
        case .mcp:
            if let selection = mcpStore.selection(forToolId: appModel.selectedMcpToolId) {
                McpToolDetailView(services: mcpServices, selection: selection)
                    .id(appModel.selectedMcpToolId)
            } else {
                emptyDetail
            }
        case .time, .insights:
            emptyDetail
        }
    }

    @ViewBuilder
    private var pluginDetail: some View {
        if let folder = pluginsStore.selectedFolder, let selection = PluginSelection.resolve(key: appModel.selectedPluginId, in: folder) {
            PluginDetailView(services: pluginsServices, selection: selection, config: folder.config)
                .id(appModel.selectedPluginId)
        } else {
            emptyDetail
        }
    }

    private var emptyDetail: some View {
        ContentUnavailableView(
            "Nothing selected", systemImage: appModel.selection.symbolName, description: Text("Pick an item from the list to see its details."))
    }

    private func badgeCount(for section: SidebarSection) -> Int {
        switch section {
        case .inbox: inboxContext.countedEntries.count
        case .projects: settings.ignoredProjects.split(projectsStore.repositories).counted.count
        case .agents: coordinator.sessionsStore.attentionCount
        case .tasks: tasksCoordinator.store.attentionCount
        case .slack: slackCoordinator.store.totalUnread
        case .mcp: mcpStore.failedCount
        case .calendar, .time, .plugins, .insights, .settings: 0
        }
    }

    private func approvalActions(for repository: GitRepository) -> ApprovalActions {
        ApprovalActions(
            review: ApprovalReview(projectsStore: projectsStore, path: repository.path),
            revoke: { Task { await projectsStore.revokeApproval(path: repository.path) } }
        )
    }

    private var selectedRepository: GitRepository? {
        projectsStore.repositories.first { $0.path == appModel.selectedProjectId }
    }
}
