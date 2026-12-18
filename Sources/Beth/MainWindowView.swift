import AppKit
import BethCore
import SwiftUI

struct MainWindowView: View {
    @Bindable var appModel: AppModel
    let projectsStore: ProjectsStore
    let settings: AppSettings
    let opener: TerminalOpener
    let registry: TerminalViewRegistry
    let coordinator: AgentCoordinator
    let calendarCoordinator: CalendarCoordinator
    let tmetricStore: TMetricStore
    let tasksCoordinator: TasksCoordinator
    let slackCoordinator: SlackCoordinator
    let discoveryStore: McpDiscoveryStore
    let mcpStore: McpServersStore
    let mcpWidgets: McpWidgetsStore
    let pluginsStore: PluginsStore
    let inboxContext: InboxContext
    let connectionStatus: ConnectionStatus
    let settingsServices: SettingsServices
    @Environment(GitActionsStore.self) private var gitActions
    @State private var commandInstall = BethCommandInstallModel()
    @State private var paletteFocus = PaletteFocusMemory()

    var body: some View {
        GeometryReader { proxy in
            VStack(spacing: 0) {
                MainWindowBanners(
                    commandInstall: commandInstall, discoveryStore: discoveryStore, tmetricStore: tmetricStore,
                    focusCoordinator: inboxContext.focus, appModel: appModel)
                splitView
                if opener.terminalStore.isDrawerVisible {
                    TerminalDrawerView(opener: opener, registry: registry, maximumHeight: max(proxy.size.height - 220, 140))
                }
            }
            .disabled(appModel.isPaletteVisible)
            .accessibilityHidden(appModel.isPaletteVisible)
        }
        .frame(minWidth: 980, minHeight: 600)
        .background(MainWindowReader())
        .toolbar { MainWindowToolbar(opener: opener) }
        .sheet(
            item: Binding(get: { gitActions.sheet }, set: { gitActions.sheet = $0 })
        ) { sheet in
            GitSheetHost(sheet: sheet, store: gitActions, repositories: projectsStore.repositories)
        }
        .overlay {
            if appModel.isPaletteVisible {
                PaletteOverlay(context: paletteContext) { afterwards in
                    appModel.paletteAfterDismiss = afterwards
                    appModel.isPaletteVisible = false
                }
            }
        }
        .onChange(of: appModel.isPaletteVisible) {
            if appModel.isPaletteVisible {
                paletteFocus.remember()
            } else {
                paletteFocus.restore()
                runAfterPalette()
            }
        }
        .sheet(item: $appModel.mcpSheet) { target in
            McpRunSheet(services: mcpServices, target: target)
        }
        .sheet(item: $appModel.pluginRun) { runnable in
            PluginRunSheet(services: pluginsServices, runnable: runnable)
        }
        .sheet(item: $appModel.pluginAction) { plan in
            PluginActionSheet(services: pluginsServices, plan: plan)
        }
        .sheet(item: $appModel.startTaskItem) { item in
            StartTaskSheetHost(
                item: item, coordinator: tasksCoordinator,
                services: StartTaskServices(projectsStore: projectsStore, settings: settings, tmetricStore: tmetricStore, opener: opener)
            ) { appModel.startTaskItem = nil }
        }
        .modifier(VoiceSheets(appModel: appModel, coordinator: coordinator, tmetricStore: tmetricStore))
        .bethCommandInstallAlerts(commandInstall)
        .modifier(AgentStopDialogs(flow: coordinator.stopFlow))
        .onAppear {
            ActivationPolicy.windowOpened()
            tmetricStore.viewerAppeared()
            commandInstall.offerOnFirstLaunch()
        }
        .onDisappear {
            ActivationPolicy.windowClosed()
            tmetricStore.viewerDisappeared()
        }
        .onChange(of: opener.terminalStore.tabs.map(\.id)) {
            registry.syncWithTabs(opener.terminalStore.tabs)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            connectionStatus.refreshTokens()
            Task { await projectsStore.refreshIfStale() }
        }
        .onChange(of: appModel.pendingVoiceCommand, initial: true) {
            guard let text = appModel.pendingVoiceCommand else { return }
            appModel.pendingVoiceCommand = nil
            VoiceCommandRunner.run(text, context: paletteContext)
        }
        .onChange(of: visibleSections, initial: true) {
            if !visibleSections.contains(appModel.selection) { appModel.selection = .agents }
        }
    }

    private var paletteContext: PaletteContext {
        PaletteContext(
            appModel: appModel, opener: opener, settings: settings, projectsStore: projectsStore, coordinator: coordinator,
            tasksCoordinator: tasksCoordinator, mcpStore: mcpStore, mcpWidgets: mcpWidgets, pluginsStore: pluginsStore,
            connectionStatus: connectionStatus,
            openSettings: {
                ActivationPolicy.bringToFront()
                appModel.selection = .settings
            })
    }

    private var mcpServices: McpRunnerServices {
        McpRunnerServices(store: mcpStore, widgets: mcpWidgets, opener: opener, settings: settings, appModel: appModel)
    }

    private var pluginsServices: PluginsServices {
        PluginsServices(store: pluginsStore, opener: opener, settings: settings, appModel: appModel)
    }

    private func runAfterPalette() {
        let action = appModel.paletteAfterDismiss
        appModel.paletteAfterDismiss = nil
        action?()
    }

    private var visibleSections: [SidebarSection] {
        SidebarSection.visible(with: connectionStatus.services)
    }

    private var splitView: some View {
        NavigationSplitView {
            List(visibleSections, selection: $appModel.selection) { section in
                Label(section.title, systemImage: section.symbolName)
                    .badge(settings.alerts.isShown(section.alertArea) ? badgeCount(for: section) : 0)
                    .modifier(SectionAlertMenu(section: section, alerts: settings.alerts))
                    .tooltip(section.summary)
                    .tag(section)
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 210, max: 280)
        } content: {
            if appModel.selection == .inbox {
                InboxListView(context: inboxContext, appModel: appModel)
                    .navigationSplitViewColumnWidth(min: 320, ideal: 400, max: 560)
            } else if appModel.selection == .projects {
                ProjectsListView(projectsStore: projectsStore, ignoredProjects: settings.ignoredProjects, appModel: appModel)
                    .navigationSplitViewColumnWidth(min: 260, ideal: 320, max: 440)
            } else if appModel.selection == .plugins {
                PluginsListView(services: pluginsServices, appModel: appModel)
                    .navigationSplitViewColumnWidth(min: 300, ideal: 380, max: 520)
            } else if appModel.selection == .agents {
                AgentsListView(coordinator: coordinator, appModel: appModel)
                    .navigationSplitViewColumnWidth(min: 300, ideal: 380, max: 520)
            } else if appModel.selection == .calendar {
                CalendarListView(store: calendarCoordinator.store, settings: settings, appModel: appModel, coordinator: calendarCoordinator)
                    .navigationSplitViewColumnWidth(min: 300, ideal: 380, max: 520)
            } else if appModel.selection == .tasks {
                TasksListView(coordinator: tasksCoordinator, appModel: appModel)
                    .navigationSplitViewColumnWidth(min: 320, ideal: 400, max: 560)
            } else if appModel.selection == .slack {
                SlackListView(coordinator: slackCoordinator, appModel: appModel)
                    .navigationSplitViewColumnWidth(min: 320, ideal: 400, max: 560)
            } else if appModel.selection == .time {
                TimeSectionView(store: tmetricStore)
                    .navigationSplitViewColumnWidth(min: 300, ideal: 380, max: 520)
            } else if appModel.selection == .mcp {
                McpListView(services: mcpServices, appModel: appModel)
                    .navigationSplitViewColumnWidth(min: 320, ideal: 400, max: 560)
            } else if appModel.selection == .insights {
                InsightsView(store: settingsServices.insightStore, opener: opener, settings: settings, appModel: appModel)
                    .navigationSplitViewColumnWidth(min: 380, ideal: 520, max: 760)
            } else if appModel.selection == .settings {
                SettingsTabListView(appModel: appModel)
                    .navigationSplitViewColumnWidth(min: 180, ideal: 220, max: 280)
            } else {
                SectionDetailView(section: appModel.selection)
            }
        } detail: {
            detail
        }
    }

    @ViewBuilder
    private var detail: some View {
        if appModel.selection == .settings {
            SettingsDetailView(services: settingsServices, tab: appModel.settingsTab)
        } else if appModel.selection == .inbox, let entry = inboxContext.entry(id: appModel.selectedInboxId) {
            InboxDetailView(entry: entry, context: inboxContext)
        } else if appModel.selection == .projects, let repository = selectedRepository {
            ProjectDetailView(
                repository: repository, opener: opener, modelId: settings.modelId(for: .session), approval: approvalActions(for: repository))
        } else if appModel.selection == .agents, let snapshot = coordinator.sessionsStore.snapshot(id: appModel.selectedSessionId ?? "") {
            AgentDetailView(snapshot: snapshot, coordinator: coordinator, opening: appModel.searchOpening(for: snapshot.id))
        } else if appModel.selection == .calendar, let event = calendarCoordinator.store.event(id: appModel.selectedMeetingId ?? "") {
            CalendarDetailView(event: event, formatter: calendarCoordinator.store.formatter, coordinator: calendarCoordinator)
        } else if appModel.selection == .tasks, let item = tasksCoordinator.store.items.first(where: { $0.id == appModel.selectedTaskId }) {
            TaskDetailView(item: item, coordinator: tasksCoordinator).id(item.id)
        } else if appModel.selection == .slack, let item = slackCoordinator.store.item(id: appModel.selectedSlackId) {
            SlackDetailView(item: item, coordinator: slackCoordinator)
        } else if appModel.selection == .plugins, let folder = pluginsStore.selectedFolder,
            let selection = PluginSelection.resolve(key: appModel.selectedPluginId, in: folder)
        {
            PluginDetailView(services: pluginsServices, selection: selection, config: folder.config)
                .id(appModel.selectedPluginId)
        } else if appModel.selection == .mcp, let selection = mcpStore.selection(forToolId: appModel.selectedMcpToolId) {
            McpToolDetailView(services: mcpServices, selection: selection)
                .id(appModel.selectedMcpToolId)
        } else if appModel.selection == .insights {
            ContentUnavailableView(
                "Insights", systemImage: "lightbulb", description: Text("Suggestions stay suggestions. Nothing changes until you act."))
        } else {
            ContentUnavailableView(
                "Nothing selected",
                systemImage: appModel.selection.symbolName,
                description: Text("Pick an item from the list to see its details.")
            )
        }
    }

    private func badgeCount(for section: SidebarSection) -> Int {
        switch section {
        case .inbox: inboxContext.countedEntries.count
        case .projects: settings.ignoredProjects.split(projectsStore.repositories).counted.count
        case .agents: coordinator.sessionsStore.attentionCount
        case .tasks: tasksCoordinator.store.attentionCount
        case .slack: slackCoordinator.store.totalUnread
        case .mcp: mcpStore.failedCount
        default: 0
        }
    }

    private func approvalActions(for repository: GitRepository) -> ApprovalActions {
        ApprovalActions(
            approve: { Task { await projectsStore.approve(path: repository.path) } },
            revoke: { Task { await projectsStore.revokeApproval(path: repository.path) } }
        )
    }

    private var selectedRepository: GitRepository? {
        projectsStore.repositories.first { $0.path == appModel.selectedProjectId }
    }
}
