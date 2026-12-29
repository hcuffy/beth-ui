import AppKit
import BethCore
import SwiftUI

struct BethApp: App {
    @NSApplicationDelegateAdaptor(BethApplicationDelegate.self) var applicationDelegate
    @State var appModel: AppModel
    @State var settings: AppSettings
    @State var projectsStore: ProjectsStore
    @State var terminalStore: TerminalSessionStore
    @State var terminalRegistry: TerminalViewRegistry
    @State var coordinator: AgentCoordinator
    @State var gitActions: GitActionsStore
    @State var customAccountsStore: CustomAccountsStore
    @State var calendarCoordinator: CalendarCoordinator
    @State var tmetricStore: TMetricStore
    @State var tasksCoordinator: TasksCoordinator
    @State var slackCoordinator: SlackCoordinator
    @State var focusCoordinator: FocusCoordinator
    @State var tokenRefresher: TokenRefresher
    @State var discoveryStore: McpDiscoveryStore
    @State var mcpStore: McpServersStore
    @State var mcpWidgets: McpWidgetsStore
    @State var pluginsStore = PluginsStore()
    @State var connectionStatus: ConnectionStatus
    @State var inboxStore = InboxStore(storage: InboxTriageStorage())
    @State var localTasksStore = LocalTasksStore(storage: LocalTaskStorage())
    @State var helperHost = HelperServerHost(supervisor: AppLaunch.supervisor)
    @State var connectorHost: ConnectorHost
    @State var hotkeyHost = GlobalHotkeyHost(settings: GlobalHotkeySettings())
    @State var insightStore: InsightStore
    @State var insightSchedule: InsightScheduleCoordinator
    @State var updateStore = BethApp.makeUpdateStore()
    @Environment(\.openWindow) private var openWindow
    let secretStore: VaultSecretStore
    let startup = AppLaunch.sequence
    let supervisor = AppLaunch.supervisor

    init() {
        let keychain = VaultSecretStore(backing: KeychainSecretStore())
        secretStore = keychain
        let oauth = McpOAuthServices(secretStore: keychain)
        let accountsStore = Self.makeCustomAccountsStore(secretStore: keychain, oauth: oauth)
        _customAccountsStore = State(initialValue: accountsStore)
        let servers = Self.makeMcpServersStore(accounts: accountsStore, secretStore: keychain, oauth: oauth)
        _mcpStore = State(initialValue: servers)
        let loadedSettings = AppSettings()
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
        _insightSchedule = State(initialValue: InsightScheduleCoordinator(store: loadedInsightStore, supervisor: AppLaunch.supervisor))
        _connectorHost = State(
            initialValue: ConnectorHost(settings: loadedSettings.connector, secretStore: keychain, supervisor: AppLaunch.supervisor))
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
        VoiceControlCoordinator.shared.attach(appModel: model)
        var taskFactory = TaskClientFactory(secrets: keychain, settings: loadedSettings)
        taskFactory.isPollingAllowed = { [startup] in startup.allows(.tasks) }
        taskFactory.supervisor = supervisor
        _tasksCoordinator = State(initialValue: TasksCoordinator(factory: taskFactory, appModel: model, settings: loadedSettings))
        let slackFactory = SlackClientFactory(secrets: keychain)
        slackFactory.allows = { [startup] feature in startup.allows(feature) }
        slackFactory.supervisor = supervisor
        _slackCoordinator = State(initialValue: SlackCoordinator(factory: slackFactory, appModel: model, settings: loadedSettings))
        _focusCoordinator = State(
            initialValue: FocusCoordinator(factory: slackFactory, appModel: model, settings: loadedSettings, tmetricStore: loadedTMetricStore))
        _tokenRefresher = State(
            initialValue: Self.makeTokenRefresher(
                tasks: _tasksCoordinator.wrappedValue, slack: _slackCoordinator.wrappedValue, focus: _focusCoordinator.wrappedValue))
        _coordinator = State(
            initialValue: Self.makeCoordinator(appModel: model, settings: loadedSettings, terminalStore: loadedTerminalStore))
    }

    private var settingsServices: SettingsServices {
        SettingsServices(
            settings: settings, projectsStore: projectsStore, secretStore: settingsSecretStore,
            customAccountsStore: customAccountsStore, tmetricStore: tmetricStore, discoveryStore: discoveryStore,
            coordinator: coordinator, calendarCoordinator: calendarCoordinator, connectorHost: connectorHost, hotkeyHost: hotkeyHost,
            insightStore: insightStore, focusCoordinator: focusCoordinator, updateStore: updateStore,
            tokenRefresher: tokenRefresher, connectionStatus: connectionStatus, mcpWidgets: mcpWidgets)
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
            sessionsStore: SessionsStore(sources: sources, supervision: SessionsSupervision(supervisor: AppLaunch.supervisor)),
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

    var helperDependencies: HelperAppDependencies {
        HelperAppDependencies(
            coordinator: coordinator, tasksCoordinator: tasksCoordinator, slackCoordinator: slackCoordinator, tmetricStore: tmetricStore,
            projectsStore: projectsStore, opener: opener, settings: settings, connectionStatus: connectionStatus)
    }

    var connectorData: ConnectorDataSource {
        ConnectorDataSource(
            ConnectorDependencies(
                sessions: coordinator.sessionsStore, calendar: calendarCoordinator.store, inbox: inboxContext, tmetric: tmetricStore,
                connectionStatus: connectionStatus, localTasks: localTasksStore, gate: connectorHost.gate))
    }

    private var opener: TerminalOpener {
        TerminalOpener(appModel: appModel, projectsStore: projectsStore, terminalStore: terminalStore)
    }

    private var paletteContext: PaletteContext {
        PaletteContext(
            appModel: appModel, opener: opener, settings: settings, projectsStore: projectsStore, coordinator: coordinator,
            tasksCoordinator: tasksCoordinator, mcpStore: mcpStore, mcpWidgets: mcpWidgets, pluginsStore: pluginsStore,
            connectionStatus: connectionStatus, focus: focusCoordinator, inbox: inboxContext, insightStore: insightStore,
            openSettings: { [appModel] in
                ActivationPolicy.bringToFront()
                appModel.selection = .settings
            })
    }

    private var conflictDependencies: ConflictWindowDependencies {
        ConflictWindowDependencies(projectsStore: projectsStore, settings: settings, gitActions: gitActions)
    }

    var openMainWindow: @MainActor @Sendable () -> Void {
        { [openWindow] in openWindow(id: "main") }
    }

    func wireMainWindowOpening() {
        let open = openMainWindow
        coordinator.openMainWindow = open
        tasksCoordinator.openMainWindow = open
        slackCoordinator.openMainWindow = open
        focusCoordinator.openMainWindow = open
        VoiceCoordinator.shared.openMainWindow = open
        VoiceCoordinator.shared.runCommand = { text, reveal in VoiceCommandRunner.run(text, context: paletteContext.revealing(with: reveal)) }
        WakeRefresh.observe { [tmetricStore, tasksCoordinator, slackCoordinator] in
            tmetricStore.handleWake()
            tasksCoordinator.store.handleWake()
            slackCoordinator.store.handleWake()
        }
        VoiceControlCoordinator.shared.openMainWindow = open
        calendarCoordinator.showMeeting = { [appModel] meetingId in
            appModel.selection = .calendar
            appModel.selectedMeetingId = meetingId
            open()
            ActivationPolicy.bringToFront()
        }
    }

    var body: some Scene {
        MenuBarExtra {
            MenuBarPanel(
                coordinator: coordinator, opener: opener, calendarCoordinator: calendarCoordinator, tmetricStore: tmetricStore,
                tasksCoordinator: tasksCoordinator, slackCoordinator: slackCoordinator,
                inboxContext: inboxContext, connectionStatus: connectionStatus
            )
            .environment(startup)
            .environment(supervisor)
        } label: {
            MenuBarLabel(severity: coordinator.sessionsStore.severity, inboxContext: inboxContext)
                .task { await startUp() }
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
            .environment(startup)
            .environment(supervisor)
            .modifier(CrashReportOnLaunch())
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
