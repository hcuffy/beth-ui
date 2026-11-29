import BethCore

struct McpOAuthServices: Sendable {
    let records: McpOAuthRecordStore
    let provider: McpOAuthTokenProvider
    let tokenSources: McpTokenSourceFactory
    private let http: McpAuthHttpClient

    init(secretStore: any SecretStore) {
        let http = McpAuthHttpClient()
        let records = McpOAuthRecordStore(secretStore: secretStore)
        let provider = McpOAuthTokenProvider(store: records, http: http)
        self.http = http
        self.records = records
        self.provider = provider
        tokenSources = McpTokenSourceFactory(provider: provider)
    }

    @MainActor
    func attachLogin(to servers: McpServersStore) {
        let flow = McpOAuthFlow(http: http, presenter: McpWebAuthPresenter(), store: records)
        servers.loginCoordinator = McpLoginCoordinator(
            servers: servers, dependencies: McpLoginDependencies(flow: flow, provider: provider, records: records))
    }
}
