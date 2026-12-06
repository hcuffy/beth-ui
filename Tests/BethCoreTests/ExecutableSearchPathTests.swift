import Foundation
import Testing

@testable import BethCore

@Suite(.usesPipes)
struct ExecutableSearchPathTests {
    private func makeExecutable(named name: String, in directory: String) throws {
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        let path = directory + "/" + name
        try "#!/bin/sh\n".write(toFile: path, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: path)
    }

    private func configuration(runner: FakeCommandRunner, environmentPath: String = "/usr/bin:/bin") -> ExecutableSearchPathConfiguration {
        ExecutableSearchPathConfiguration(environmentPath: environmentPath, shell: "/bin/sh", runner: runner)
    }

    @Test func loginShellPathIsUsedForBareCommands() async throws {
        let root = NSTemporaryDirectory() + "beth-tests-\(UUID().uuidString)"
        defer { try? FileManager.default.removeItem(atPath: root) }
        try makeExecutable(named: "node", in: root + "/shell-bin")
        let runner = FakeCommandRunner { request in
            #expect(request.arguments == ["-l", "-c", "printf %s \"$PATH\""])
            return CommandResult(standardOutput: "welcome banner\n\(root)/shell-bin:/usr/bin")
        }
        var settings = configuration(runner: runner)
        settings.homebrewDirectories = []
        settings.homebrewOptionRoot = root + "/none"
        let resolver = await ExecutableSearchPath(configuration: settings).resolver(for: "node")
        #expect(resolver.resolve("node") == root + "/shell-bin/node")
        #expect(resolver.pathValue.contains(root + "/shell-bin"))
    }

    @Test func homebrewOptionDirectoriesAreSearched() async throws {
        let root = NSTemporaryDirectory() + "beth-tests-\(UUID().uuidString)"
        defer { try? FileManager.default.removeItem(atPath: root) }
        try makeExecutable(named: "node", in: root + "/opt/node@22/bin")
        var settings = configuration(runner: FakeCommandRunner { _ in CommandResult(standardOutput: "", exitCode: 1) })
        settings.homebrewDirectories = [root + "/brew-bin"]
        settings.homebrewOptionRoot = root + "/opt"
        let directories = await ExecutableSearchPath(configuration: settings).directories()
        #expect(directories.contains(root + "/brew-bin"))
        #expect(directories.contains(root + "/opt/node@22/bin"))
        let resolver = await ExecutableSearchPath(configuration: settings).resolver()
        #expect(resolver.resolve("node") == root + "/opt/node@22/bin/node")
    }

    @Test func newerVersionedHomebrewFormulaeComeFirst() async throws {
        let root = NSTemporaryDirectory() + "beth-tests-\(UUID().uuidString)"
        defer { try? FileManager.default.removeItem(atPath: root) }
        for version in ["22", "24", "9"] { try makeExecutable(named: "node", in: root + "/opt/node@\(version)/bin") }
        var settings = configuration(runner: FakeCommandRunner { _ in CommandResult(standardOutput: "", exitCode: 1) })
        settings.homebrewDirectories = []
        settings.homebrewOptionRoot = root + "/opt"
        let resolver = await ExecutableSearchPath(configuration: settings).resolver()
        #expect(resolver.resolve("node") == root + "/opt/node@24/bin/node")
    }

    @Test func loginShellRunsOnceAndResultIsCached() async {
        let counter = RequestLog()
        let runner = FakeCommandRunner { request in
            counter.record(request)
            return CommandResult(standardOutput: "/one:/two:/one")
        }
        let search = ExecutableSearchPath(configuration: configuration(runner: runner))
        let first = await search.directories()
        let second = await search.directories()
        #expect(first == second)
        #expect(counter.requests.count == 1)
        #expect(first.filter { $0 == "/one" }.count == 1)
    }

    @Test func failingLoginShellFallsBackToTheOtherDirectories() async {
        let runner = FakeCommandRunner { _ in throw CommandRunnerError.timedOut }
        let directories = await ExecutableSearchPath(configuration: configuration(runner: runner, environmentPath: "/custom/bin")).directories()
        #expect(directories.first == "/custom/bin")
        #expect(directories.contains("/opt/homebrew/bin"))
        #expect(directories.contains("/usr/local/bin"))
    }

    @Test func absoluteCommandsSkipTheLoginShell() async {
        let counter = RequestLog()
        let runner = FakeCommandRunner { request in
            counter.record(request)
            return CommandResult(standardOutput: "/one")
        }
        let resolver = await ExecutableSearchPath(configuration: configuration(runner: runner)).resolver(for: "/bin/sh")
        #expect(resolver.resolve("/bin/sh") == "/bin/sh")
        #expect(counter.requests.isEmpty)
    }
}
