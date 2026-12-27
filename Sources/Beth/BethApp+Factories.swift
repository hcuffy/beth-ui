import BethCore
import Foundation

extension BethApp {
    static func makeUpdateStore() -> UpdateStore {
        var dependencies = UpdateDependencies.live(support: BethSupportPaths())
        dependencies.supervisor = AppLaunch.supervisor
        let store = UpdateStore(settings: UpdateSettings(), dependencies: dependencies)
        store.onReleaseFound = { release in
            Task { await NotificationService.shared.postUpdateAvailable(release) }
        }
        return store
    }

    static func startUpdates(_ store: UpdateStore, delegate: BethApplicationDelegate) {
        delegate.installPendingUpdate = { [store] in store.installPendingUpdateOnQuit() }
        store.startAutomaticChecks()
    }

    static func makeCustomAccountsStore(secretStore: VaultSecretStore, oauth: McpOAuthServices) -> CustomAccountsStore {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let store = CustomAccountsStore(
            storage: CustomAccountsStorage(),
            secretStore: secretStore,
            tester: CustomAccountTester(
                secretStore: secretStore, mcp: McpConnectionTester(clientVersion: version), tokenSources: oauth.tokenSources)
        )
        store.oauthSessions = oauth.provider
        return store
    }

    static func makeTMetricStore(settings: AppSettings, accounts: CustomAccountsStore, secretStore: VaultSecretStore) -> TMetricStore {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let configuration = McpClientConfiguration.polling(every: TMetricStoreDependencies.defaultPollInterval, clientVersion: version)
        let tester = CustomAccountTester(secretStore: secretStore, mcp: McpConnectionTester(clientVersion: version))
        var dependencies = TMetricStoreDependencies(
            tester: tester, makeClient: { [configuration] launch in McpClient(launch: launch, configuration: configuration) })
        dependencies.isAllowed = { AppLaunch.sequence.allows(.tmetric) }
        dependencies.supervisor = AppLaunch.supervisor
        return TMetricStore(settings: settings, accounts: accounts, dependencies: dependencies)
    }

    static func makeMcpServersStore(accounts: CustomAccountsStore, secretStore: VaultSecretStore, oauth: McpOAuthServices) -> McpServersStore {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        var configuration = McpClientConfiguration()
        configuration.clientVersion = version
        configuration.callTimeout = .seconds(60)
        let tester = CustomAccountTester(secretStore: secretStore, mcp: McpConnectionTester(clientVersion: version))
        var dependencies = McpServersDependencies(
            makeClient: { [configuration] endpoint in McpClient(endpoint: endpoint, configuration: configuration) },
            resolveEndpoint: { config in tester.mcpRequest(for: config, pending: [:]) },
            tokenSources: oauth.tokenSources)
        dependencies.supervisor = AppLaunch.supervisor
        let store = McpServersStore(accounts: accounts, dependencies: dependencies)
        oauth.attachLogin(to: store)
        return store
    }

    static func makeGitActions(projectsStore: ProjectsStore, settings: AppSettings) -> GitActionsStore {
        var service = GitActionService(pushPolicy: { await MainActor.run { GitPushPolicy(protectedBranches: settings.protectedBranches) } })
        service.approvals = UserDefaultsRepositoryApprovals()
        return GitActionsStore(
            service: service,
            queries: GitRepositoryQueries(runner: ProcessCommandRunner(timeout: 30)),
            onChanged: { path in await projectsStore.refreshRepository(at: path) }
        )
    }

    static func makeConnectionProbes(accounts: CustomAccountsStore, calendarStore: CalendarStore) -> ConnectionProbes {
        ConnectionProbes(
            mcpServerIds: {
                accounts.mcpServers.filter { account in
                    if case .mcp(let config) = account.kind { config.isEnabled } else { false }
                }
                .map(\.id)
            },
            calendarAccessGranted: { calendarStore.accessState == .granted })
    }

    var settingsSecretStore: NotifyingSecretStore {
        NotifyingSecretStore(base: secretStore) { [connectionStatus, tokenRefresher] account in
            Task { @MainActor in
                connectionStatus.refreshTokens()
                guard let integration = Integration(keychainAccount: account) else { return }
                await tokenRefresher.tokenChanged(for: integration)
            }
        }
    }

    static func makeTokenRefresher(tasks: TasksCoordinator, slack: SlackCoordinator, focus: FocusCoordinator) -> TokenRefresher {
        TokenRefresher(
            targets: TokenRefreshTargets(tasks: tasks.store, slack: slack.store, focus: focus.store, vacation: focus.vacation.store))
    }
}
