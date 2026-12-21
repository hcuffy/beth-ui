import Foundation
import Synchronization
import Testing

@testable import BethCore

@Suite(.usesPipes)
@MainActor
struct McpLoginCoordinatorTests {
    @MainActor private final class Fixture {
        let directory = NSTemporaryDirectory() + "beth-tests-\(UUID().uuidString)"
        let accounts: CustomAccountsStore
        let servers: McpServersStore
        let records: McpOAuthRecordStore
        let coordinator: McpLoginCoordinator
        let clients = LockedBox<[GatedClient]>([])
        let accountId = UUID()

        init(presenter: any McpWebAuthPresenting) {
            let secrets = InMemorySecretStore()
            let tester = CustomAccountTester(secretStore: secrets, mcp: McpConnectionTester())
            accounts = CustomAccountsStore(
                storage: CustomAccountsStorage(paths: BethSupportPaths(directory: directory)), secretStore: secrets, tester: tester
            ).loaded()
            let records = McpOAuthRecordStore(secretStore: secrets)
            self.records = records
            let id = accountId
            let created = clients
            servers = McpServersStore(
                accounts: accounts,
                dependencies: McpServersDependencies(
                    makeClient: { _ in
                        let client = GatedClient(isLoggedIn: { records.hasRecord(for: id) })
                        created.withLock { $0.append(client) }
                        return client
                    },
                    resolveEndpoint: { tester.mcpRequest(for: $0, pending: [:]) }))
            let http = FakeAuthHttp { request in
                switch request.url?.absoluteString {
                case "https://mcp.example.com/.well-known/oauth-protected-resource/mcp": McpAuthFixtures.json(McpAuthFixtures.resourceMetadata)
                case "https://auth.example.com/.well-known/oauth-authorization-server":
                    McpAuthFixtures.json(McpAuthFixtures.serverMetadata())
                case "https://auth.example.com/register": McpAuthFixtures.json(#"{"client_id":"client-1"}"#, status: 201)
                case "https://auth.example.com/token": McpAuthFixtures.json(McpAuthFixtures.tokenBody)
                default: nil
                }
            }
            let provider = McpOAuthTokenProvider(store: records, http: http)
            accounts.oauthSessions = provider
            coordinator = McpLoginCoordinator(
                servers: servers,
                dependencies: McpLoginDependencies(
                    flow: McpOAuthFlow(http: http, presenter: presenter, store: records), provider: provider, records: records))
            servers.loginCoordinator = coordinator
        }

        deinit { try? FileManager.default.removeItem(atPath: directory) }

        func addHttp(headers: [CustomDraftEntry] = []) throws {
            var draft = CustomAccountDraft(kind: .mcpHttp)
            draft.id = accountId
            draft.name = "remote"
            draft.url = "https://mcp.example.com/mcp"
            draft.headers = headers
            try accounts.save(try #require(draft.build()))
        }
    }

    private func fixture(presenter: AnsweringPresenter = AnsweringPresenter { AnsweringPresenter.approve($0) }) -> Fixture {
        Fixture(presenter: presenter)
    }

    @Test func connectingToAServerThatAnswers401ShowsNeedsLogin() async throws {
        let fixture = fixture()
        try fixture.addHttp()
        await fixture.servers.connect(id: fixture.accountId)
        #expect(fixture.servers.state(for: fixture.accountId) == .needsLogin(McpAuthChallenge()))
        #expect(fixture.servers.state(for: fixture.accountId).tools.isEmpty)
        #expect(fixture.servers.failedCount == 1)
        let entries = McpPaletteEntries.serverEntries(fixture.servers)
        #expect(entries.map(\.action) == [.needsLogin(serverId: fixture.accountId)])
        #expect(entries.first?.item.subtitle == "Log in in the MCP section.")
    }

    @Test func loginStoresTheRecordShutsDownTheOldClientAndReloadsTools() async throws {
        let presenter = AnsweringPresenter { AnsweringPresenter.approve($0) }
        let fixture = fixture(presenter: presenter)
        try fixture.addHttp()
        await fixture.servers.connect(id: fixture.accountId)
        #expect(!fixture.coordinator.isLoggedIn(accountId: fixture.accountId))
        await fixture.coordinator.login(accountId: fixture.accountId)
        #expect(fixture.coordinator.isLoggedIn(accountId: fixture.accountId))
        #expect(fixture.coordinator.authorizationHosts[fixture.accountId] == "auth.example.com")
        #expect(fixture.servers.state(for: fixture.accountId).tools.map(\.name) == ["echo"])
        let clients = fixture.clients.withLock { $0 }
        #expect(clients.count == 2)
        #expect(clients.first?.shutdownCount == 1)
        #expect(fixture.coordinator.runningAccountIds.isEmpty)
    }

    @Test func aCancelledLoginLeavesTheStateAlone() async throws {
        let fixture = fixture(presenter: AnsweringPresenter { _ in throw McpAuthError.cancelled })
        try fixture.addHttp()
        await fixture.servers.connect(id: fixture.accountId)
        await fixture.coordinator.login(accountId: fixture.accountId)
        #expect(fixture.servers.state(for: fixture.accountId) == .needsLogin(McpAuthChallenge()))
        #expect(!fixture.coordinator.isLoggedIn(accountId: fixture.accountId))
        #expect(fixture.coordinator.runningAccountIds.isEmpty)
    }

    @Test func aLoginErrorBecomesASingleLineFailure() async throws {
        let fixture = fixture(
            presenter: AnsweringPresenter { url in
                let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
                let state = items.first { $0.name == "state" }?.value ?? ""
                return McpAuthFixtures.url("beth://oauth/callback?error=access_denied&state=\(state)")
            })
        try fixture.addHttp()
        await fixture.servers.connect(id: fixture.accountId)
        await fixture.coordinator.login(accountId: fixture.accountId)
        guard case .failed(let message, _) = fixture.servers.state(for: fixture.accountId) else {
            Issue.record("expected failed")
            return
        }
        #expect(message.hasPrefix("The login was not completed:"))
        #expect(message.contains("access_denied"))
        #expect(!message.contains("\n"))
        #expect(!fixture.coordinator.isLoggedIn(accountId: fixture.accountId))
        #expect(fixture.coordinator.canRetryLogin(accountId: fixture.accountId))
        #expect(fixture.servers.failedCount == 1)
    }

    @Test func aCancelledLoginDoesNotOfferARetryFlag() async throws {
        let fixture = fixture(presenter: AnsweringPresenter { _ in throw McpAuthError.cancelled })
        try fixture.addHttp()
        await fixture.servers.connect(id: fixture.accountId)
        await fixture.coordinator.login(accountId: fixture.accountId)
        #expect(!fixture.coordinator.canRetryLogin(accountId: fixture.accountId))
    }

    @Test func aSecondStartWhileALoginRunsIsIgnored() async throws {
        let presenter = AnsweringPresenter { url in
            try await Task.sleep(for: .milliseconds(200))
            return AnsweringPresenter.approve(url)
        }
        let fixture = fixture(presenter: presenter)
        try fixture.addHttp()
        await fixture.servers.connect(id: fixture.accountId)
        let first = Task { await fixture.coordinator.login(accountId: fixture.accountId) }
        let second = Task { await fixture.coordinator.login(accountId: fixture.accountId) }
        await first.value
        await second.value
        #expect(presenter.callCount == 1)
    }

    @Test func cancellingARunningLoginEndsItWithoutAnError() async throws {
        let presenter = AnsweringPresenter { _ in
            try await Task.sleep(for: .seconds(30))
            throw McpAuthError.cancelled
        }
        let fixture = fixture(presenter: presenter)
        try fixture.addHttp()
        await fixture.servers.connect(id: fixture.accountId)
        let running = Task { await fixture.coordinator.login(accountId: fixture.accountId) }
        try await Task.sleep(for: .milliseconds(100))
        #expect(fixture.coordinator.isRunning(accountId: fixture.accountId))
        fixture.coordinator.cancel(accountId: fixture.accountId)
        await running.value
        #expect(fixture.servers.state(for: fixture.accountId) == .needsLogin(McpAuthChallenge()))
        #expect(!fixture.coordinator.isRunning(accountId: fixture.accountId))
    }

    @Test func logOutDeletesTheRecordAndReturnsToNeedsLogin() async throws {
        let fixture = fixture()
        try fixture.addHttp()
        await fixture.servers.connect(id: fixture.accountId)
        await fixture.coordinator.login(accountId: fixture.accountId)
        await fixture.coordinator.logOut(accountId: fixture.accountId)
        #expect(!fixture.records.hasRecord(for: fixture.accountId))
        #expect(!fixture.coordinator.isLoggedIn(accountId: fixture.accountId))
        #expect(fixture.servers.state(for: fixture.accountId) == .needsLogin(McpAuthChallenge()))
    }

    @Test func removingTheAccountDuringLoginSavesNothing() async throws {
        let holder = LockedBox<Fixture?>(nil)
        let presenter = AnsweringPresenter { url in
            let target = holder.withLock { $0 }
            await MainActor.run { try? target?.accounts.remove(id: target?.accountId ?? UUID()) }
            return AnsweringPresenter.approve(url)
        }
        let fixture = fixture(presenter: presenter)
        holder.withLock { $0 = fixture }
        try fixture.addHttp()
        await fixture.servers.connect(id: fixture.accountId)
        await fixture.coordinator.login(accountId: fixture.accountId)
        #expect(!fixture.records.hasRecord(for: fixture.accountId))
        #expect(fixture.servers.enabledServers.isEmpty)
    }

    @Test func staticAuthorizationHeaderHidesLogin() throws {
        var authorizationEntry = CustomDraftEntry(value: "Bearer test-token")
        authorizationEntry.name = "Authorization"
        authorizationEntry.isSecret = true
        let fixture = fixture()
        try fixture.addHttp(headers: [authorizationEntry])
        let account = try #require(fixture.accounts.mcpServers.first)
        #expect(!fixture.coordinator.supportsLogin(account))
    }

    @Test func widgetsTreatNeedsLoginAsUnavailable() async throws {
        let widgetFixture = McpWidgetsFixture(failure: .needsLogin(McpAuthChallenge()))
        let id = try widgetFixture.addHttp()
        let widget = try widgetFixture.pin(serverId: id)
        await widgetFixture.widgets.refresh(id: widget.id)
        #expect(widgetFixture.servers.state(for: id) == .needsLogin(McpAuthChallenge()))
        #expect(widgetFixture.widgets.state(for: widget.id) == .failed(message: "Log in in the MCP section."))
        #expect(widgetFixture.client.calls.isEmpty)
    }
}
