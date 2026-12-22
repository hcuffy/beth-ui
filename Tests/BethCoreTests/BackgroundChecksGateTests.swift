import Testing

@testable import BethCore

@MainActor
struct BackgroundChecksGateTests {
    @Test func startsRunAtOnceWhenNothingIsPaused() {
        let gate = BackgroundChecksGate()
        var started: [String] = []
        gate.run { started.append("slack") }
        #expect(started == ["slack"])
        #expect(!gate.isPaused)
    }

    @Test func pausedStartsWaitUntilResumeAndRunOnceInOrder() {
        let gate = BackgroundChecksGate()
        gate.pause()
        var started: [String] = []
        gate.run { started.append("updates") }
        gate.run { started.append("slack") }
        #expect(started.isEmpty)
        #expect(gate.isPaused)
        gate.resume()
        gate.resume()
        #expect(started == ["updates", "slack"])
        #expect(!gate.isPaused)
        gate.run { started.append("tasks") }
        #expect(started == ["updates", "slack", "tasks"])
    }
}
