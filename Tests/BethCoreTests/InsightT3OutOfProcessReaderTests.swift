import Foundation
import Testing

@testable import BethCore

struct InsightT3OutOfProcessReaderTests {
    private let request = InsightT3ReadRequest(
        path: "/tmp/a b;c/statev2.sqlite", since: Date(timeIntervalSince1970: 1_700_000_000), byteBudget: 1000, busyTimeoutMilliseconds: 10)

    private func reader(_ executable: String?, timeout: TimeInterval = 60) -> InsightT3OutOfProcessReader {
        InsightT3OutOfProcessReader(executable: executable, runner: ProcessCommandRunner(timeout: timeout))
    }

    private func validOutput() throws -> String {
        let session = InsightParsedSession(
            id: "t3-a", events: [InsightSessionEvent(date: Date(timeIntervalSince1970: 1_700_000_100), kind: .prompt("Check the build"))],
            tool: .t3Code)
        return try #require(InsightT3WireResult(result: InsightT3ReadResult(sessions: [session], bytesRead: 9, outcome: .read)).encoded())
    }

    @Test func readsTheSessionsTheHelperPrints() async throws {
        let fixture = try HelperScriptFixture()
        defer { fixture.remove() }
        let path = try fixture.script("cat <<'JSON'\n\(try validOutput())\nJSON")
        let result = await reader(path).read(request)
        #expect(result.outcome == .read)
        #expect(result.bytesRead == 9)
        #expect(result.sessions.map(\.id) == ["t3-a"])
    }

    @Test func passesTheSubcommandAndValuesAsSeparateArguments() async throws {
        let fixture = try HelperScriptFixture()
        defer { fixture.remove() }
        let path = try fixture.script("for argument in \"$@\"; do echo \"$argument\"; done > \"\(fixture.directory)/arguments.txt\"\necho '{}'")
        _ = await reader(path).read(request)
        let recorded = try String(contentsOfFile: fixture.directory + "/arguments.txt", encoding: .utf8).split(separator: "\n").map(String.init)
        #expect(recorded == [InsightT3ReaderCommand.name] + request.commandArguments)
        #expect(recorded.contains("/tmp/a b;c/statev2.sqlite"))
    }

    @Test func aNonZeroExitIsAFailureEvenWithValidJson() async throws {
        let fixture = try HelperScriptFixture()
        defer { fixture.remove() }
        let path = try fixture.script("echo 'secret path /x' >&2\ncat <<'JSON'\n\(try validOutput())\nJSON\nexit 3")
        #expect(await reader(path).read(request).outcome == .failed)
    }

    @Test func garbageOutputIsAFailure() async throws {
        let fixture = try HelperScriptFixture()
        defer { fixture.remove() }
        #expect(await reader(try fixture.script("echo 'not json'")).read(request).outcome == .failed)
        #expect(await reader(try fixture.script("true")).read(request).outcome == .failed)
    }

    @Test func aCrashingHelperIsAFailureAndTheCallerKeepsRunning() async throws {
        let fixture = try HelperScriptFixture()
        defer { fixture.remove() }
        let result = await reader(try fixture.script("kill -SEGV $$")).read(request)
        #expect(result.outcome == .failed)
        #expect(result.sessions.isEmpty)
    }

    @Test func aSlowHelperIsStoppedAtTheTimeout() async throws {
        let fixture = try HelperScriptFixture()
        defer { fixture.remove() }
        let path = try fixture.script("exec sleep 300")
        let started = ContinuousClock.now
        let result = await reader(path, timeout: 0.3).read(request)
        #expect(result.outcome == .timedOut)
        #expect(ContinuousClock.now - started < .seconds(60))
    }

    @Test func cancellationStopsTheHelper() async throws {
        let fixture = try HelperScriptFixture()
        defer { fixture.remove() }
        let path = try fixture.script("echo $$ > \"\(fixture.directory)/pid.txt\"\nexec sleep 300")
        let task = Task { await reader(path, timeout: 120).read(request) }
        let pidFile = fixture.directory + "/pid.txt"
        let isRunning = await waitUntil(.seconds(60)) {
            (try? String(contentsOfFile: pidFile, encoding: .utf8))?.hasSuffix("\n") == true
        }
        #expect(isRunning)
        let started = ContinuousClock.now
        task.cancel()
        let result = await task.value
        #expect(result.outcome == .cancelled)
        #expect(ContinuousClock.now - started < .seconds(60))
        let pid = try #require(
            Int32(String(contentsOfFile: pidFile, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)))
        #expect(await waitUntil(.seconds(30)) { kill(pid, 0) != 0 })
    }

    private func waitUntil(_ limit: Duration, _ condition: () -> Bool) async -> Bool {
        let deadline = ContinuousClock.now + limit
        while ContinuousClock.now < deadline {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(20))
        }
        return condition()
    }

    @Test func aMissingHelperIsAFailure() async {
        #expect(await reader(nil).read(request).outcome == .failed)
        #expect(await reader("/nonexistent/beth").read(request).outcome == .failed)
    }

    @Test func aRunnerErrorIsAFailure() async {
        let runner = FakeCommandRunner { _ in throw CommandRunnerError.outputTooLarge }
        let result = await InsightT3OutOfProcessReader(executable: "/x", runner: runner).read(request)
        #expect(result.outcome == .failed)
    }

    @Test func theRealHelperReadsAFixtureDatabase() async throws {
        let executable = try #require(RealHelperLocation.executable(), "BethCLI is built next to the test bundle")
        let home = InsightFixtureHome()
        defer { home.remove() }
        try home.addT3Messages([("thread-1", "A real question about the build", home.hoursAgo(1), "user")])
        let readRequest = InsightT3ReadRequest(
            path: home.path + "/.t3/userdata/statev2.sqlite", since: home.now - 86_400, byteBudget: 10_000, busyTimeoutMilliseconds: 50)
        let result = await reader(executable, timeout: 30).read(readRequest)
        #expect(result.outcome == .read)
        #expect(result.sessions.map(\.id) == ["t3-thread-1"])
        let missing = await reader(executable, timeout: 30).read(
            InsightT3ReadRequest(path: home.path + "/none.sqlite", since: home.now, byteBudget: 10, busyTimeoutMilliseconds: 10))
        #expect(missing.outcome == .unreadable)
    }
}

enum RealHelperLocation {
    static func executable(filePath: String = #filePath) -> String? {
        let root = ((filePath as NSString).deletingLastPathComponent as NSString).deletingLastPathComponent as NSString
        let repository = root.deletingLastPathComponent
        let name = InsightT3HelperLocator.developmentExecutableName
        #if DEBUG
            let configurations = ["debug", "release"]
        #else
            let configurations = ["release", "debug"]
        #endif
        let candidates = configurations.flatMap { [$0, "arm64-apple-macosx/" + $0] }.map {
            repository + "/.build/" + $0 + "/" + name
        }
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0) }
    }
}
