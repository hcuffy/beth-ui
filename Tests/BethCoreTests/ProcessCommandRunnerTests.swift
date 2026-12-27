import BethCore
import Foundation
import Testing

@Suite(.usesPipes, .serialized)
struct ProcessCommandRunnerTests {
    @Test func capturesOutputErrorAndExitCode() async throws {
        let request = CommandRequest(executable: "/bin/sh", arguments: ["-c", "echo out; echo err 1>&2; exit 3"])
        let result = try await ProcessCommandRunner().run(request)
        #expect(result.standardOutput == "out\n")
        #expect(result.standardError == "err\n")
        #expect(result.exitCode == 3)
    }

    @Test func appliesEnvironmentOverridesAndWorkingDirectory() async throws {
        var request = CommandRequest(executable: "/bin/sh", arguments: ["-c", "echo $BETH_PROBE; pwd"], workingDirectory: "/private/tmp")
        request.environmentOverrides = ["BETH_PROBE": "42"]
        let result = try await ProcessCommandRunner().run(request)
        #expect(result.standardOutput == "42\n/private/tmp\n")
    }

    @Test func largeOutputIsNotLost() async throws {
        let request = CommandRequest(executable: "/bin/sh", arguments: ["-c", "yes abcdefghij | head -c 2000000"])
        let result = try await ProcessCommandRunner().run(request)
        #expect(result.standardOutput.utf8.count == 2_000_000)
    }

    @Test func endlessOutputStopsTheProcessAtTheLimit() async throws {
        let request = CommandRequest(executable: "/usr/bin/yes", arguments: [String(repeating: "x", count: 1023)])
        await #expect(throws: CommandRunnerError.outputTooLarge) { try await ProcessCommandRunner(timeout: 60).run(request) }
    }

    @Test func hundredConcurrentProcessesComplete() async throws {
        let runner = ProcessCommandRunner()
        let started = Date()
        let exitCodes = try await withThrowingTaskGroup(of: Int32.self) { group in
            for _ in 0..<100 {
                group.addTask { try await runner.run(CommandRequest(executable: "/bin/sleep", arguments: ["0.2"])).exitCode }
            }
            var codes: [Int32] = []
            for try await code in group {
                codes.append(code)
            }
            return codes
        }
        #expect(exitCodes.count == 100)
        #expect(exitCodes.allSatisfy { $0 == 0 })
        #expect(Date().timeIntervalSince(started) < 8)
    }

    @Test func timeoutReturnsTimedOutQuickly() async {
        let started = Date()
        await #expect(throws: CommandRunnerError.timedOut) {
            try await ProcessCommandRunner(timeout: 0.5).run(CommandRequest(executable: "/bin/sleep", arguments: ["5"]))
        }
        #expect(Date().timeIntervalSince(started) < 4)
    }

    @Test func timeoutFinishesEvenWhenGrandchildKeepsPipeOpen() async {
        let started = Date()
        await #expect(throws: CommandRunnerError.timedOut) {
            try await ProcessCommandRunner(timeout: 0.5).run(CommandRequest(executable: "/bin/sh", arguments: ["-c", "sleep 5 & wait"]))
        }
        #expect(Date().timeIntervalSince(started) < 4)
    }

    @Test func exitedProcessWithLingeringGrandchildStillReturnsOutput() async throws {
        let started = Date()
        let request = CommandRequest(executable: "/bin/sh", arguments: ["-c", "sleep 30 & echo $!; echo done"])
        let result = try await ProcessCommandRunner(timeout: 60).run(request)
        let elapsed = Date().timeIntervalSince(started)
        let lines = result.standardOutput.split(separator: "\n")
        if let grandchild = lines.first.flatMap({ pid_t($0) }) { kill(grandchild, SIGKILL) }
        #expect(lines.last == "done")
        #expect(elapsed < 20)
    }

    @Test func launchFailureIsReported() async {
        await #expect(throws: CommandRunnerError.self) {
            try await ProcessCommandRunner().run(CommandRequest(executable: "/nonexistent/binary", arguments: []))
        }
    }

    @Test func cancellationStopsTheProcess() async {
        let started = Date()
        let task = Task { try await ProcessCommandRunner(timeout: 20).run(CommandRequest(executable: "/bin/sleep", arguments: ["10"])) }
        try? await Task.sleep(for: .milliseconds(200))
        task.cancel()
        let outcome = await task.result
        #expect(throws: CancellationError.self) { try outcome.get() }
        #expect(Date().timeIntervalSince(started) < 3)
    }
}
