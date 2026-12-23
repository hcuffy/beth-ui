import Foundation
import Testing

@testable import BethCore

struct InsightT3WireTests {
    private func session(_ id: String = "t3-a", events: [InsightT3WireEvent]) -> InsightT3WireSession {
        InsightT3WireSession(id: id, events: events)
    }

    private func encode(_ wire: InsightT3WireResult) throws -> String {
        try #require(wire.encoded())
    }

    private func wire(sessions: [InsightT3WireSession], outcome: InsightT3ReadOutcome = .read) -> InsightT3WireResult {
        var result = InsightT3WireResult(result: InsightT3ReadResult())
        result.outcome = outcome
        result.sessions = sessions
        return result
    }

    @Test func resultSurvivesTheRoundTrip() throws {
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let original = InsightT3ReadResult(
            sessions: [InsightParsedSession(id: "t3-a", events: [InsightSessionEvent(date: date, kind: .prompt("Check the build"))], tool: .t3Code)],
            bytesRead: 42, outcome: .busy)
        let text = try encode(InsightT3WireResult(result: original))
        let parsed = InsightT3WireResult.parse(text)
        #expect(parsed.outcome == .busy)
        #expect(parsed.bytesRead == 42)
        #expect(parsed.sessions.map(\.id) == ["t3-a"])
        #expect(parsed.sessions.first?.events.first?.kind == .prompt("Check the build"))
        #expect(parsed.sessions.first?.tool == .t3Code)
    }

    @Test(arguments: ["", "not json", "{}", "[]", "{\"version\":1}", "null"])
    func malformedOutputIsAFailure(_ text: String) {
        #expect(InsightT3WireResult.parse(text).outcome == .failed)
    }

    @Test func unknownVersionIsAFailure() throws {
        var result = wire(sessions: [])
        result.version = 2
        #expect(InsightT3WireResult.parse(try encode(result)).outcome == .failed)
    }

    @Test(arguments: [InsightT3ReadOutcome.timedOut, .failed, .cancelled])
    func theHelperCannotClaimAnOutcomeOnlyTheParentDecides(_ outcome: InsightT3ReadOutcome) throws {
        let text = try encode(wire(sessions: [], outcome: outcome))
        #expect(InsightT3WireResult.parse(text).outcome == .failed)
    }

    @Test func negativeByteCountIsAFailure() throws {
        var result = wire(sessions: [])
        result.bytesRead = -1
        #expect(InsightT3WireResult.parse(try encode(result)).outcome == .failed)
    }

    @Test func emptySessionIdOrPromptIsAFailure() throws {
        let event = InsightT3WireEvent(time: 1, prompt: "Hello there")
        #expect(InsightT3WireResult.parse(try encode(wire(sessions: [session("", events: [event])]))).outcome == .failed)
        let empty = InsightT3WireEvent(time: 1, prompt: "\u{7}")
        #expect(InsightT3WireResult.parse(try encode(wire(sessions: [session(events: [empty])]))).outcome == .failed)
    }

    @Test func tooManyEventsAreAFailure() throws {
        let event = InsightT3WireEvent(time: 1, prompt: "Hello there")
        let events = Array(repeating: event, count: InsightT3SessionReader.maximumRows + 1)
        #expect(InsightT3WireResult.parse(try encode(wire(sessions: [session(events: events)]))).outcome == .failed)
    }

    @Test func tooLongSessionIdIsAFailure() throws {
        let event = InsightT3WireEvent(time: 1, prompt: "Hello there")
        let id = String(repeating: "a", count: InsightT3WireResult.maximumIdLength + 1)
        #expect(InsightT3WireResult.parse(try encode(wire(sessions: [session(id, events: [event])]))).outcome == .failed)
    }

    @Test func promptsAreCutAndStrippedOfControlCharacters() throws {
        let long = String(repeating: "x", count: InsightT3SessionReader.maximumTextLength * 3)
        let events = [InsightT3WireEvent(time: 1, prompt: "a\u{1B}[31mb" + long)]
        let parsed = InsightT3WireResult.parse(try encode(wire(sessions: [session(events: events)])))
        guard case .prompt(let text)? = parsed.sessions.first?.events.first?.kind else {
            Issue.record("Expected a prompt")
            return
        }
        #expect(text.count == InsightT3SessionReader.maximumTextLength)
        #expect(!text.contains("\u{1B}"))
    }

    @Test func outputOverTheLimitIsAFailure() {
        let text = String(repeating: " ", count: InsightT3WireResult.maximumOutputBytes + 1)
        #expect(InsightT3WireResult.parse(text).outcome == .failed)
    }
}
