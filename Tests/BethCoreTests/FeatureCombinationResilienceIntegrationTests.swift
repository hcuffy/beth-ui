import Foundation
import Testing

@testable import BethCore

@MainActor
struct FeatureCombinationResilienceIntegrationTests {
    @Test func safeModeEngagedBetweenWidgetTicksStopsFurtherRefreshes() async throws {
        let supervisor = makeSupervisor()
        let sleeper = FakeSleeper()
        let fixture = McpWidgetsFixture(
            supervision: McpWidgetsSupervision(supervisor: supervisor, sleep: { try await sleeper.sleep($0) }))
        let id = try fixture.addHttp()
        try fixture.pin(serverId: id)
        fixture.widgets.viewerAppeared(.inbox)
        fixture.widgets.start()
        #expect(await eventually { fixture.client.calls.count >= 1 })
        supervisor.pause(.mcpWidgets, reason: .safeMode)
        sleeper.wake()
        await settle()
        let afterPause = fixture.client.calls.count
        sleeper.wake()
        await settle()
        #expect(fixture.client.calls.count == afterPause)
        fixture.widgets.stop()
    }

}

struct FeatureCombinationConnectorIntegrationTests {
    private func request(token: String? = ConnectorFixtures.token) -> ConnectorHttpRequest {
        var headers: [String: String] = [:]
        if let token { headers["authorization"] = "Bearer \(token)" }
        return ConnectorHttpRequest(method: "POST", path: "/mcp", headers: headers, body: ConnectorFixtures.body("initialize"))
    }

    private func toolCall(sessionId: String) -> ConnectorHttpRequest {
        ConnectorHttpRequest(
            method: "POST", path: "/mcp",
            headers: ["authorization": "Bearer \(ConnectorFixtures.token)", "mcp-session-id": sessionId],
            body: ConnectorFixtures.body("tools/call", params: ["name": .string("list_today")]))
    }

    @Test func rateLimitedToolCallsDoNotRunTheTool() async throws {
        let tools = FakeConnectorTools()
        let gateway = ConnectorGateway(
            dependencies: ConnectorGatewayDependencies(
                token: { ConnectorFixtures.token }, config: { ConnectorFixtures.config() }, tools: tools,
                log: LogRecorder().sink, rateLimiter: ConnectorRateLimiter(perSecond: 3, perMinute: 60, now: { 0 })))
        let session = try #require(await gateway.handle(request()).headers["Mcp-Session-Id"])
        #expect(await gateway.handle(toolCall(sessionId: session)).status == 200)
        #expect(await gateway.handle(toolCall(sessionId: session)).status == 200)
        #expect(tools.recordedCalls == ["list_today", "list_today"])
        #expect(await gateway.handle(toolCall(sessionId: session)).status == 429)
        #expect(tools.recordedCalls == ["list_today", "list_today"])
    }

    @Test func unauthenticatedFloodThenAuthenticatedInitializeStillWorks() async {
        let tools = FakeConnectorTools()
        let recorder = LogRecorder()
        let gateway = ConnectorGateway(
            dependencies: ConnectorGatewayDependencies(
                token: { ConnectorFixtures.token }, config: { ConnectorFixtures.config() }, tools: tools, log: recorder.sink))
        for _ in 0..<50 { _ = await gateway.handle(request(token: "wrong")) }
        #expect(await gateway.handle(request()).status == 200)
        #expect(tools.recordedCalls.isEmpty)
        #expect(recorder.recorded.contains("-:rejected-auth"))
    }
}

struct FeatureCombinationVoiceIntegrationTests {
    private func route(_ text: String, _ surroundings: VoiceControlSurroundings) -> VoiceControlRoute {
        VoiceControlRoute.resolve(text, language: .english, surroundings: surroundings)
    }

    @Test func replySheetAllowsConfirmAndScrollButNotGitCommands() {
        let sheet = VoiceControlSurroundings(isAppActive: true, isModalOpen: true, isReplyPending: true)
        #expect(route("confirm", sheet) == .control(.confirm))
        #expect(route("cancel", sheet) == .control(.cancel))
        #expect(route("scroll down", sheet) == .direct(.scroll(.down)))
        #expect(route("pull main", sheet) == .ignore(.modalOpen))
        #expect(route("open projects", sheet) == .ignore(.modalOpen))
    }

    @Test func vacationReturnChangeBetweenAskAndPerformRefusesStaleEnable() {
        var asked = VoiceLiveState()
        asked.hasSlack = true
        asked.isVacationEnabled = false
        asked.vacationReturnText = "Monday"
        var current = asked
        current.vacationReturnText = "Tuesday"
        #expect(
            VoiceActionPlanner.refusal(for: .setVacation(true), askedIn: asked, current: current)
                == "The return date changed. Say the command again.")
    }

    @Test func timerChangeBetweenAskAndPerformRefusesStopTimer() {
        var asked = VoiceLiveState()
        asked.hasTMetric = true
        asked.timer = .running(TMetricTimer(taskName: "Old", projectName: nil, startTime: Date()))
        var current = asked
        current.timer = .running(TMetricTimer(taskName: "New", projectName: nil, startTime: Date()))
        #expect(VoiceActionPlanner.refusal(for: .stopTimer, askedIn: asked, current: current) == "The timer changed. Say the command again.")
    }
}
