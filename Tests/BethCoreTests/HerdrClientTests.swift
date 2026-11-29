import Foundation
import Testing

@testable import BethCore

struct HerdrClientTests {
    private let sample = """
        {"id":"cli:agent:list","result":{"agents":[
        {"agent":"claude","agent_status":"working","cwd":"/work/alpha","pane_id":"w1:p1","terminal_title_stripped":"Alpha task","focused":true},
        {"agent":"claude","agent_status":"blocked","cwd":"/work/beta","pane_id":"w1:p2"},
        {"agent":"claude","agent_status":"done","cwd":"/work/gamma","pane_id":"w2:p1"},
        {"agent":"claude","agent_status":"idle","cwd":"/work/delta","pane_id":"w2:p2"},
        {"agent":"claude","agent_status":"idle","cwd":"/work/evil","pane_id":"--help"}
        ],"type":"agent_list"}}
        """

    @Test func parsesAgentsAndMapsStatuses() {
        let agents = HerdrParser.parse(sample)
        #expect(agents.map(\.status) == [.working, .needsPermission, .doneUnseen, .idle])
        #expect(agents.first?.paneId == "w1:p1")
        #expect(agents.first?.title == "Alpha task")
        #expect(HerdrParser.parse("not json").isEmpty)
    }

    @Test func validatesPaneIds() {
        #expect(HerdrClient.isValidPaneId("w8:p1"))
        #expect(!HerdrClient.isValidPaneId("-x"))
        #expect(!HerdrClient.isValidPaneId("w1; rm"))
        #expect(!HerdrClient.isValidPaneId(""))
    }

    @Test func runsListAndFocusThroughRunner() async throws {
        let log = RequestLog()
        let runner = FakeCommandRunner { request in
            log.record(request)
            return CommandResult(standardOutput: request.arguments.contains("list") ? sample : "")
        }
        let client = HerdrClient(executable: "/opt/homebrew/bin/herdr", runner: runner)
        #expect(try await client.agents().count == 4)
        #expect(await client.focus(paneId: "w1:p1"))
        #expect(await !client.focus(paneId: "--bad"))
        #expect(log.requests.map(\.arguments) == [["agent", "list"], ["agent", "focus", "w1:p1"]])
    }

    @Test func nonZeroExitThrows() async {
        let runner = FakeCommandRunner { _ in CommandResult(standardOutput: "", exitCode: 1) }
        let client = HerdrClient(executable: "/x/herdr", runner: runner)
        await #expect(throws: CommandRunnerError.self) { try await client.agents() }
    }

    @Test func pollIntervalBacksOffAndRecovers() {
        var interval = PollInterval()
        #expect(interval.next == .seconds(3))
        interval.record(success: false)
        #expect(interval.next == .seconds(30))
        interval.record(success: true)
        #expect(interval.next == .seconds(3))
    }
}
