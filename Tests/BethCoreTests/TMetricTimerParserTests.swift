import Foundation
import Testing

@testable import BethCore

struct TMetricTimerParserTests {
    @Test func runningTimerFromJson() throws {
        let text = """
            {"running":true,"timer":{"id":1,"startTime":"2025-03-01T09:00:00","endTime":null,"note":"a note",
            "task":{"id":4,"name":"Write tests"},"project":{"id":2,"name":"Example Project"}}}
            """
        let timer = try #require(try TMetricTimerParser.parse(text))
        #expect(timer.taskName == "Write tests")
        #expect(timer.projectName == "Example Project")
        let start = try #require(timer.startTime)
        let expected = Calendar.current.date(from: DateComponents(year: 2025, month: 3, day: 1, hour: 9))
        #expect(start == expected)
    }

    @Test func noteIsUsedWhenThereIsNoTask() throws {
        let timer = try #require(
            try TMetricTimerParser.parse(#"{"running":true,"timer":{"startTime":"2025-03-01T09:00:00+01:00","note":"Only a note"}}"#))
        #expect(timer.taskName == "Only a note")
        #expect(timer.startTime == ISO8601DateFormatter().date(from: "2025-03-01T08:00:00Z"))
    }

    @Test func noTimerCases() throws {
        #expect(try TMetricTimerParser.parse(#"{"running":false,"timer":null}"#) == nil)
        #expect(try TMetricTimerParser.parse("null") == nil)
        #expect(try TMetricTimerParser.parse("  ") == nil)
        #expect(try TMetricTimerParser.parse("No active timer.") == nil)
        #expect(try TMetricTimerParser.parse(#"{"id":1,"startTime":"2025-03-01T09:00:00","endTime":"2025-03-01T10:00:00","note":"x"}"#) == nil)
    }

    @Test func plainTextTimer() throws {
        let timer = try #require(try TMetricTimerParser.parse("Task: Review\nProject: Example Project\nStarted: 2025-03-01T09:00:00Z"))
        #expect(timer.taskName == "Review")
        #expect(timer.projectName == "Example Project")
        #expect(timer.startTime != nil)
    }

    @Test func malformedOutputThrows() {
        #expect(throws: TMetricError.unreadableOutput) { try TMetricTimerParser.parse("something unexpected happened") }
        #expect(throws: TMetricError.unreadableOutput) { try TMetricTimerParser.parse("[1,2,3]") }
        #expect(throws: TMetricError.unreadableOutput) { try TMetricTimerParser.parse(#"{"running":true,"timer":{"id":1}}"#) }
        #expect(throws: TMetricError.unreadableOutput) { try TMetricTimerParser.parse(#"{"running":true,"timer":"oops"}"#) }
    }

    @Test func elapsedTextAndMenuBarLine() {
        let start = Date(timeIntervalSince1970: 1_000_000)
        let timer = TMetricTimer(taskName: "Write tests", startTime: start)
        #expect(timer.elapsedText(now: start.addingTimeInterval(72 * 60 + 30)) == "1:12")
        #expect(timer.elapsedText(now: start.addingTimeInterval(5 * 60)) == "0:05")
        #expect(timer.menuBarLine(now: start.addingTimeInterval(72 * 60)) == "Timer: Write tests · 1:12")
        #expect(TMetricTimer(taskName: "No start").menuBarLine() == "Timer: No start")
    }

    @Test func serviceCallsTheActiveTimerTool() async throws {
        let client = RecordingToolClient(answer: #"{"running":true,"timer":{"note":"Service task","startTime":"2025-03-01T09:00:00"}}"#)
        let timer = try await TMetricService(client: client).activeTimer()
        #expect(timer?.taskName == "Service task")
        #expect(client.calls == [McpToolCall(name: "tmetric_get_active_timer", isSafeToRetry: true)])
    }

    @Test func serviceReportsMalformedOutput() async {
        let client = RecordingToolClient(answer: "garbage")
        await #expect(throws: TMetricError.unreadableOutput) { try await TMetricService(client: client).activeTimer() }
    }
}
