import Foundation
import Testing

@testable import BethCore

@Suite(.usesPipes)
@MainActor
struct McpServerStartSupervisionTests {
    private let supervisor = makeSupervisor()

    private func fixture(failure: McpTestError?) -> McpWidgetsFixture {
        McpWidgetsFixture(failure: failure, supervision: McpWidgetsSupervision(supervisor: supervisor))
    }

    @Test func aServerThatCannotLaunchFaultsMcpServersAndNamesTheServer() async throws {
        let fixture = fixture(failure: .launchFailed("no such file"))
        let id = try fixture.addHttp(name: "example")
        await fixture.servers.connect(id: id)
        #expect(fixture.servers.isFaulted)
        #expect(supervisor.health(of: .mcpServers).faultReport?.message == "example: Could not start the server: no such file")
    }

    @Test func aDroppedConnectionIsATransientFailureThatRetries() async throws {
        let fixture = fixture(failure: .closed)
        let id = try fixture.addHttp()
        await fixture.servers.connect(id: id)
        #expect(!fixture.servers.isFaulted)
        if case .retrying = supervisor.health(of: .mcpServers) {} else { Issue.record("expected retrying") }
    }

    @Test func fiveDroppedConnectionsInARowFault() async throws {
        let fixture = fixture(failure: .closed)
        let id = try fixture.addHttp()
        for _ in 0..<5 { await fixture.servers.connect(id: id) }
        #expect(fixture.servers.isFaulted)
    }

    @Test func aConnectedServerKeepsMcpServersRunning() async throws {
        let fixture = fixture(failure: nil)
        let id = try fixture.addHttp()
        await fixture.servers.connect(id: id)
        #expect(supervisor.health(of: .mcpServers) == .running)
        #expect(supervisor.supervisedFeatures.contains(.mcpServers))
    }

    @Test func widgetsStopReconnectingAFailedServerWhileMcpServersIsFaulted() async throws {
        let fixture = fixture(failure: .launchFailed("no such file"))
        let id = try fixture.addHttp()
        let widget = try fixture.pin(serverId: id)
        fixture.widgets.viewerAppeared(.inbox)
        await fixture.widgets.refreshDueWidgets()
        #expect(fixture.client.connectCount == 1)
        fixture.advance(minutes: 10)
        await fixture.widgets.refreshDueWidgets()
        #expect(fixture.client.connectCount == 1)
        #expect(fixture.widgets.state(for: widget.id) == .failed(message: "MCP servers are stopped. Use Retry to start them again."))
    }

    @Test func widgetsOfAConnectedServerKeepRefreshingWhileAnotherServerIsFaulted() async throws {
        let fixture = fixture(failure: nil)
        let id = try fixture.addHttp()
        let widget = try fixture.pin(serverId: id)
        fixture.widgets.viewerAppeared(.inbox)
        await fixture.widgets.refreshDueWidgets()
        supervisor.report(McpTestError.launchFailed("other"), for: .mcpServers)
        fixture.advance(minutes: 10)
        await fixture.widgets.refreshDueWidgets()
        #expect(fixture.client.calls.count == 2)
        if case .loaded = fixture.widgets.state(for: widget.id) {} else { Issue.record("expected loaded") }
    }

    @Test func aServerThatNeverConnectedStillConnectsWhileMcpServersIsFaulted() async throws {
        let fixture = fixture(failure: nil)
        let id = try fixture.addHttp(name: "healthy")
        let widget = try fixture.pin(serverId: id)
        supervisor.report(McpTestError.launchFailed("other server"), for: .mcpServers)
        #expect(fixture.servers.state(for: id) == .idle)
        await fixture.widgets.refresh(id: widget.id)
        #expect(fixture.client.connectCount == 1)
        if case .loaded = fixture.widgets.state(for: widget.id) {} else { Issue.record("expected loaded") }
    }

    @Test func resumeReconnectsEveryFailedServer() async throws {
        let fixture = fixture(failure: .launchFailed("no such file"))
        let id = try fixture.addHttp()
        await fixture.servers.connect(id: id)
        #expect(fixture.client.connectCount == 1)
        await supervisor.resume(.mcpServers)
        #expect(await eventually { fixture.client.connectCount == 2 })
    }

    @Test func reconnectingKeepsCountingFailuresUntilASuccess() async throws {
        let fixture = fixture(failure: .closed)
        let id = try fixture.addHttp()
        for _ in 0..<5 { await fixture.servers.reconnect(id: id) }
        #expect(fixture.servers.isFaulted)
    }

    @Test func connectingByHandClearsTheFaultFirst() async throws {
        let fixture = fixture(failure: nil)
        let id = try fixture.addHttp()
        supervisor.report(McpTestError.launchFailed("old"), for: .mcpServers)
        #expect(fixture.servers.isFaulted)
        await fixture.servers.reconnect(id: id)
        #expect(supervisor.health(of: .mcpServers) == .running)
    }
}
