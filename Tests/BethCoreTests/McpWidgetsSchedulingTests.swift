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

    @Test func approvalRemovedWhileAnEarlierWidgetRunsStopsTheLaterOne() async throws {
        let fixture = McpWidgetsFixture()
        let id = try fixture.addHttp()
        try fixture.pin(serverId: id, notifies: true)
        let second = try fixture.pin(serverId: id, notifies: true)
        let store = fixture.widgets
        fixture.client.onCall {
            await MainActor.run {
                var unapproved = second
                unapproved.scheduledRunApproval = nil
                #expect(throws: Never.self) { try store.update(unapproved) }
            }
        }
        await store.refreshDueWidgets()
        #expect(fixture.client.calls.count == 1)
    }

    @Test func approvalRemovedWhileTheServerConnectsStopsTheCall() async throws {
        let fixture = McpWidgetsFixture()
        let id = try fixture.addHttp()
        let widget = try fixture.pin(serverId: id, notifies: true)
        let store = fixture.widgets
        fixture.client.onConnect {
            await MainActor.run {
                var unapproved = widget
                unapproved.scheduledRunApproval = nil
                try? store.update(unapproved)
            }
        }
        await store.refreshDueWidgets()
        #expect(fixture.client.connectCount == 1)
        #expect(fixture.client.calls.isEmpty)
        #expect(store.state(for: widget.id) == .idle)
    }

    @Test func aRequestChangedAndReapprovedWhileTheServerConnectsStopsTheCall() async throws {
        let fixture = McpWidgetsFixture()
        let id = try fixture.addHttp()
        let widget = try fixture.pin(serverId: id, notifies: true)
        let store = fixture.widgets
        fixture.client.onConnect {
            await MainActor.run {
                var changed = widget
                changed.arguments = ["query": .string("other")]
                changed.scheduledRunApproval = changed.currentRunApproval
                try? store.update(changed)
            }
        }
        await store.refreshDueWidgets()
        #expect(fixture.client.connectCount == 1)
        #expect(fixture.client.calls.isEmpty)
    }

    @Test func unapprovedMenuBarWidgetsAlsoShowInTheInbox() throws {
        let fixture = McpWidgetsFixture()
        let id = try fixture.addHttp()
        let widget = try fixture.pin(serverId: id, placements: [.menuBar])
        #expect(fixture.widgets.inboxWidgets.isEmpty)
        var unapproved = widget
        unapproved.scheduledRunApproval = nil
        try fixture.widgets.update(unapproved)
        #expect(fixture.widgets.inboxWidgets.map(\.id) == [widget.id])
    }
}
