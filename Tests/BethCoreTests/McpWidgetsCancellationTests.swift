import Foundation
import Testing

@testable import BethCore

@MainActor
struct McpWidgetsCancellationTests {
    private func waitingUntilCancelled() -> @Sendable () async -> Void {
        { try? await Task.sleep(for: .seconds(60)) }
    }

    @Test func aRefreshCancelledDuringACallKeepsTheLoadedValueAndRunsAgain() async throws {
        let fixture = McpWidgetsFixture()
        let id = try fixture.addHttp()
        let widget = try fixture.pin(serverId: id, notifies: true)
        await fixture.widgets.refreshDueWidgets()
        let loaded = try #require(fixture.widgets.states[widget.id])
        fixture.client.onCall(waitingUntilCancelled())
        fixture.advance(minutes: 6)
        let refresh = Task { await fixture.widgets.refreshDueWidgets() }
        #expect(await eventually { fixture.client.calls.count == 2 })
        refresh.cancel()
        await refresh.value
        #expect(fixture.widgets.states[widget.id] == loaded)
        fixture.client.onCall {}
        await fixture.widgets.refreshDueWidgets()
        #expect(fixture.client.calls.count == 3)
    }

    @Test func aRefreshCancelledDuringAConnectStoresNoFailureAndRunsAgain() async throws {
        let fixture = McpWidgetsFixture()
        let id = try fixture.addHttp()
        let widget = try fixture.pin(serverId: id, notifies: true)
        fixture.client.onConnect(waitingUntilCancelled())
        let refresh = Task { await fixture.widgets.refreshDueWidgets() }
        #expect(await eventually { fixture.servers.state(for: id) == .connecting })
        refresh.cancel()
        await refresh.value
        #expect(fixture.widgets.states[widget.id] == nil)
        #expect(fixture.servers.state(for: id) == .idle)
        fixture.client.onConnect {}
        await fixture.widgets.refreshDueWidgets()
        #expect(fixture.client.calls.count == 1)
    }
}
