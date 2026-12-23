import Testing

@testable import BethCore

@MainActor
struct McpWidgetsSchedulingTests {
    private let sleeper = FakeSleeper()
    private let supervisor = makeSupervisor()

    private func makeFixture(supervisor: FeatureSupervisor? = nil) -> McpWidgetsFixture {
        let sleeper = sleeper
        return McpWidgetsFixture(
            supervision: McpWidgetsSupervision(supervisor: supervisor ?? self.supervisor, sleep: { try await sleeper.sleep($0) }))
    }

    @Test func theSchedulerRefreshesDueWidgetsThenSleepsTheTickInterval() async throws {
        let fixture = makeFixture()
        let id = try fixture.addHttp()
        try fixture.pin(serverId: id)
        fixture.widgets.viewerAppeared(.inbox)
        fixture.widgets.start()
        #expect(await eventually { sleeper.durations.count == 1 })
        #expect(sleeper.durations == [.seconds(30)])
        #expect(await eventually { fixture.client.calls.count >= 1 })
        fixture.widgets.stop()
    }

    @Test func startingTwiceKeepsOneScheduler() async throws {
        let fixture = makeFixture()
        fixture.widgets.start()
        fixture.widgets.start()
        #expect(await eventually { sleeper.durations.count == 1 })
        await settle()
        #expect(sleeper.durations.count == 1)
        fixture.widgets.stop()
    }

    @Test func stoppingEndsTheScheduler() async throws {
        let fixture = makeFixture()
        fixture.widgets.start()
        #expect(await eventually { sleeper.durations.count == 1 })
        fixture.widgets.stop()
        sleeper.wake()
        await settle()
        #expect(sleeper.durations.count == 1)
    }

    @Test func safeModeKeepsTheSchedulerFromRunning() async throws {
        let fixture = makeFixture(supervisor: makeSupervisor(isSafeModeRequested: true))
        fixture.widgets.start()
        await settle()
        #expect(sleeper.durations.isEmpty)
    }

    @Test func widgetsAppearInTheWatchedList() {
        _ = makeFixture()
        #expect(supervisor.supervisedFeatures.contains(.mcpWidgets))
    }
}
