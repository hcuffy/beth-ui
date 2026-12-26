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
    @Environment(StartupSequence.self) private var startup
    @State private var commandInstall = BethCommandInstallModel()
    @State private var paletteFocus = PaletteFocusMemory()
    @State var columnVisibility: NavigationSplitViewVisibility = .all
    @State var sidebarFocusToRestore = false
    @FocusState var isSidebarFocused: Bool

    var body: some View {
        GeometryReader { proxy in
            VStack(spacing: 0) {
                MainWindowBanners(
                    commandInstall: commandInstall, discoveryStore: discoveryStore, tmetricStore: tmetricStore,
                    focusCoordinator: inboxContext.focus, appModel: appModel, updateStore: settingsServices.updateStore)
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
                services: StartTaskServices(projectsStore: projectsStore, settings: settings, tmetricStore: tmetricStore, opener: opener),
                isRunning: $appModel.isStartTaskRunning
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
            if startup.allows(.projects) { Task { await projectsStore.refreshIfStale() } }
        }
        .onChange(of: appModel.pendingVoiceCommand, initial: true) {
            guard let text = appModel.pendingVoiceCommand else { return }
            appModel.pendingVoiceCommand = nil
            VoiceCommandRunner.run(text, context: paletteContext)
        }
        .onChange(of: appModel.pendingVoiceControlUtterance, initial: true) {
            guard let utterance = appModel.pendingVoiceControlUtterance else { return }
            appModel.pendingVoiceControlUtterance = nil
            VoiceCommandRunner.run(utterance.text, context: paletteContext) { matched in
                VoiceControlCoordinator.shared.finish(utterance, matched: matched)
            }
        }
        .onChange(of: visibleSections, initial: true) {
            if !visibleSections.contains(appModel.selection) { appModel.selection = .inbox }
        }
    }

    private var paletteContext: PaletteContext {
        PaletteContext(
            appModel: appModel, opener: opener, settings: settings, projectsStore: projectsStore, coordinator: coordinator,
            tasksCoordinator: tasksCoordinator, mcpStore: mcpStore, mcpWidgets: mcpWidgets, pluginsStore: pluginsStore,
            connectionStatus: connectionStatus, focus: inboxContext.focus, inbox: inboxContext, insightStore: settingsServices.insightStore,
            openSettings: {
                ActivationPolicy.bringToFront()
                appModel.selection = .settings
            })
    }

    private func runAfterPalette() {
        let action = appModel.paletteAfterDismiss
        appModel.paletteAfterDismiss = nil
        action?()
    }
}
