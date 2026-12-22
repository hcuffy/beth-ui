import AppKit
import BethCore
import SwiftUI

struct BethApp: App {
    @NSApplicationDelegateAdaptor(BethApplicationDelegate.self) private var applicationDelegate
    @State private var appModel: AppModel
    @State private var settings: AppSettings
    @State private var projectsStore: ProjectsStore
    @State private var terminalStore: TerminalSessionStore
    @State private var terminalRegistry: TerminalViewRegistry
    @State private var coordinator: AgentCoordinator
    @State private var gitActions: GitActionsStore
    @State private var customAccountsStore: CustomAccountsStore
    @State private var calendarCoordinator: CalendarCoordinator
    @State private var tmetricStore: TMetricStore
    @State private var tasksCoordinator: TasksCoordinator
    @State private var slackCoordinator: SlackCoordinator
    @State private var focusCoordinator: FocusCoordinator
    @State private var discoveryStore: McpDiscoveryStore
    @State private var mcpStore: McpServersStore
    @State private var mcpWidgets: McpWidgetsStore
    @State private var pluginsStore = PluginsStore()
    @State private var connectionStatus: ConnectionStatus
    @State private var inboxStore = InboxStore(storage: InboxTriageStorage())
    @State private var localTasksStore = LocalTasksStore(storage: LocalTaskStorage())
    @State private var helperHost = HelperServerHost()
    @State private var connectorHost: ConnectorHost
    @State private var hotkeyHost = GlobalHotkeyHost(settings: GlobalHotkeySettings())
    @State private var insightStore: InsightStore
    @State private var insightSchedule: InsightScheduleCoordinator
    @State private var updateStore = BethApp.makeUpdateStore()
    @Environment(\.openWindow) private var openWindow
    private let secretStore: VaultSecretStore

    init() {
        let keychain = VaultSecretStore(backing: KeychainSecretStore())
        secretStore = keychain
        LegacyKeychainCleanup.removeNotionToken(secretStore: keychain)
        let oauth = McpOAuthServices(secretStore: keychain)
        let accountsStore = Self.makeCustomAccountsStore(secretStore: keychain, oauth: oauth)
        _customAccountsStore = State(initialValue: accountsStore)
        let servers = Self.makeMcpServersStore(accounts: accountsStore, secretStore: keychain, oauth: oauth)
        _mcpStore = State(initialValue: servers)
        let loadedSettings = AppSettings()
        VoiceCoordinator.shared.configure(settings: loadedSettings)
        NotificationService.shared.quietHours = { [loadedSettings] in loadedSettings.quietHours }
        NotificationService.shared.allowsNotifications = { [loadedSettings] in loadedSettings.alerts.allowsNotifications(from: $0) }
        _mcpWidgets = State(initialValue: McpWidgetsFactory.make(servers: servers, settings: loadedSettings))
        let calendar = CalendarCoordinator(store: CalendarCoordinator.makeStore(settings: loadedSettings))
        _calendarCoordinator = State(initialValue: calendar)
        let probes = Self.makeConnectionProbes(accounts: accountsStore, calendarStore: calendar.store)
        _connectionStatus = State(
            initialValue: ConnectionStatus(sources: ConnectionSources(secretStore: keychain, settings: loadedSettings, probes: probes)))
        let loadedTMetricStore = Self.makeTMetricStore(settings: loadedSettings, accounts: accountsStore, secretStore: keychain)
        _tmetricStore = State(initialValue: loadedTMetricStore)
        let loadedTerminalStore = TerminalSessionStore()
        _settings = State(initialValue: loadedSettings)
        let loadedInsightStore = InsightStore(settings: loadedSettings.insights, storage: InsightStorage(), scanner: InsightScanner())
        _insightStore = State(initialValue: loadedInsightStore)
        _insightSchedule = State(initialValue: InsightScheduleCoordinator(store: loadedInsightStore))
        _connectorHost = State(initialValue: ConnectorHost(settings: loadedSettings.connector, secretStore: keychain))
        _terminalStore = State(initialValue: loadedTerminalStore)
        _terminalRegistry = State(initialValue: TerminalViewRegistry(store: loadedTerminalStore, display: loadedSettings.preferences.display))
        let loadedProjectsStore = ProjectsStore(
            scanner: ProjectScanner(runner: ProcessCommandRunner(), approvals: UserDefaultsRepositoryApprovals()),
            folderPath: loadedSettings.projectsFolderPath,
            preferences: loadedSettings.preferences.projects
        )
        loadedProjectsStore.onFolderApplied = { [weak loadedSettings] path in
            loadedSettings?.projectsFolderPath = path
        }
        _projectsStore = State(initialValue: loadedProjectsStore)
        _discoveryStore = State(
            initialValue: McpDiscoveryStore(
                accounts: accountsStore,
                dependencies: McpDiscoveryDependencies(projectFolders: { loadedProjectsStore.repositories.map(\.path) })))
        _gitActions = State(initialValue: Self.makeGitActions(projectsStore: loadedProjectsStore, settings: loadedSettings))
        let model = AppModel()
        _appModel = State(initialValue: model)
        VoiceCoordinator.shared.attach(appModel: model)
        _tasksCoordinator = State(
            initialValue: TasksCoordinator(
                factory: TaskClientFactory(secrets: keychain, settings: loadedSettings), appModel: model, settings: loadedSettings))
        let slackFactory = SlackClientFactory(secrets: keychain)
        _slackCoordinator = State(initialValue: SlackCoordinator(factory: slackFactory, appModel: model, settings: loadedSettings))
        _focusCoordinator = State(
            initialValue: FocusCoordinator(factory: slackFactory, appModel: model, settings: loadedSettings, tmetricStore: loadedTMetricStore))
        _coordinator = State(
            initialValue: Self.makeCoordinator(appModel: model, settings: loadedSettings, terminalStore: loadedTerminalStore))
    }

    private var settingsServices: SettingsServices {
        SettingsServices(
            settings: settings, projectsStore: projectsStore, secretStore: settingsSecretStore,
            customAccountsStore: customAccountsStore, tmetricStore: tmetricStore, discoveryStore: discoveryStore,
            coordinator: coordinator, calendarCoordinator: calendarCoordinator, connectorHost: connectorHost, hotkeyHost: hotkeyHost,
            insightStore: insightStore, focusCoordinator: focusCoordinator, updateStore: updateStore)
    }

    private var settingsSecretStore: NotifyingSecretStore {
        NotifyingSecretStore(base: secretStore) { [connectionStatus, focusCoordinator] in
            Task { @MainActor in
                connectionStatus.refreshTokens()
                focusCoordinator.tokenChanged()
            }
        }
    }

    private static func makeCoordinator(appModel: AppModel, settings: AppSettings, terminalStore: TerminalSessionStore) -> AgentCoordinator {
        let paths = BethSupportPaths()
        let discovery = SessionDiscovery()
        let herdr = HerdrClient.locate().map { HerdrClient(executable: $0, runner: ProcessCommandRunner(timeout: 2)) }
        let sources = SessionSources(
            indexer: SessionIndexer(discovery: discovery),
            hookReader: HookEventReader(paths: paths),
            paths: paths,
            processDetector: OpenSessionDetector(runner: ProcessCommandRunner(), defaultConfigPath: discovery.defaultConfigPath),
            herdr: herdr
        )
        return AgentCoordinator(
            sessionsStore: SessionsStore(sources: sources),
            hooksManager: HooksManager(installer: HooksInstaller(command: paths.hookCommand), paths: paths),
            appModel: appModel,
            settings: settings,
            terminalStore: terminalStore
        )
    }

    private var inboxContext: InboxContext {
        InboxContext(
            appModel: appModel, store: inboxStore, agents: coordinator, tasks: tasksCoordinator, slack: slackCoordinator,
            focus: focusCoordinator, tmetric: tmetricStore, widgets: mcpWidgets, localTasks: localTasksStore)
    }

    private var helperDependencies: HelperAppDependencies {
        HelperAppDependencies(
            coordinator: coordinator, tasksCoordinator: tasksCoordinator, slackCoordinator: slackCoordinator, tmetricStore: tmetricStore,
            projectsStore: projectsStore, opener: opener, settings: settings, connectionStatus: connectionStatus)
    }

    private var connectorData: ConnectorDataSource {
        ConnectorDataSource(
            ConnectorDependencies(
                sessions: coordinator.sessionsStore, calendar: calendarCoordinator.store, inbox: inboxContext, tmetric: tmetricStore,
                connectionStatus: connectionStatus, localTasks: localTasksStore, gate: connectorHost.gate))
    }

    private var opener: TerminalOpener {
        TerminalOpener(appModel: appModel, projectsStore: projectsStore, terminalStore: terminalStore)
    }

    private var conflictDependencies: ConflictWindowDependencies {
        ConflictWindowDependencies(projectsStore: projectsStore, settings: settings, gitActions: gitActions)
    }

    private func wireMainWindowOpening() {
        let open: @MainActor @Sendable () -> Void = { [openWindow] in openWindow(id: "main") }
        coordinator.openMainWindow = open
        tasksCoordinator.openMainWindow = open
        slackCoordinator.openMainWindow = open
        focusCoordinator.openMainWindow = open
        VoiceCoordinator.shared.openMainWindow = open
        hotkeyHost.start(openMainWindow: open)
    }

    var body: some Scene {
        MenuBarExtra {
            MenuBarPanel(
                coordinator: coordinator, opener: opener, calendarCoordinator: calendarCoordinator, tmetricStore: tmetricStore,
                tasksCoordinator: tasksCoordinator, slackCoordinator: slackCoordinator,
                inboxContext: inboxContext, connectionStatus: connectionStatus)
        } label: {
            MenuBarLabel(severity: coordinator.sessionsStore.severity, inboxContext: inboxContext)
                .task {
                    applicationDelegate.shutdownServers = { [mcpStore, mcpWidgets, helperHost, connectorHost] in
                        mcpWidgets.stop()
                        helperHost.stop()
                        await connectorHost.shutdown()
                        await mcpStore.shutdownAll()
                    }
                    wireMainWindowOpening()
                    insightStore.load()
                    insightSchedule.start()
                    NotificationService.shared.delegate.setMcpWidgetResponseHandler { [appModel] _ in
                        appModel.selection = .inbox
                        openWindow(id: "main")
                        ActivationPolicy.bringToFront()
                    }
                    helperHost.start(responder: AppHelperResponder(dependencies: helperDependencies))
                    connectorHost.start(data: connectorData)
                    coordinator.start()
                    BackgroundChecksGate.shared.run {
                        Self.startUpdates(updateStore, delegate: applicationDelegate)
                        mcpWidgets.start()
                        tasksCoordinator.start()
                        slackCoordinator.start()
                        focusCoordinator.start()
                    }
                    calendarCoordinator.start()
                    await pluginsStore.refresh()
                    pluginsStore.startWatching()
                    await projectsStore.refresh()
                    projectsStore.startWatching()
                    discoveryStore.offerFirstLaunchScanIfNeeded()
                }
        }
        .menuBarExtraStyle(.window)

        Window("Beth", id: "main") {
            MainWindowView(
                appModel: appModel,
                projectsStore: projectsStore,
                settings: settings,
                opener: opener,
                registry: terminalRegistry,
                coordinator: coordinator,
                calendarCoordinator: calendarCoordinator,
                tmetricStore: tmetricStore,
                tasksCoordinator: tasksCoordinator,
                slackCoordinator: slackCoordinator,
                discoveryStore: discoveryStore,
                mcpStore: mcpStore,
                mcpWidgets: mcpWidgets,
                pluginsStore: pluginsStore,
                inboxContext: inboxContext,
                connectionStatus: connectionStatus,
                settingsServices: settingsServices
            )
            .environment(gitActions)
            .environment(settings.preferences.agents)
        }
        .defaultSize(width: 1000, height: 680)
        .commands {
            NavigationCommands(appModel: appModel, connectionStatus: connectionStatus)
            UpdateCommands(store: updateStore, appModel: appModel)
            TerminalCommands(opener: opener, registry: terminalRegistry)
        }

        WindowGroup("Resolve Conflicts", id: "conflicts", for: ConflictWindowRequest.self) { $request in
            if let request {
                ConflictResolverWindow(request: request, dependencies: conflictDependencies)
            }
        }
        .defaultSize(width: 1280, height: 800)
    }
}
