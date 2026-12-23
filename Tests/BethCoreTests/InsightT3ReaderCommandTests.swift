import Foundation
import Testing

@testable import BethCore

struct InsightT3ReaderCommandTests {
    private func arguments(_ home: InsightFixtureHome, budget: Int = 1_000_000) -> [String] {
        InsightT3ReadRequest(
            path: home.path + "/.t3/userdata/statev2.sqlite", since: home.now - 30 * 86_400, byteBudget: budget, busyTimeoutMilliseconds: 10
        ).commandArguments
    }

    private func addMessages(_ home: InsightFixtureHome, count: Int) throws {
        try home.addT3Messages(
            (0..<count).map { ("thread-\($0 % 2)", "A real question number \($0) about the build", home.hoursAgo(Double($0) + 1), "user") })
    }

    @Test func printsOneJsonLineThatTheParentCanRead() throws {
        let home = InsightFixtureHome()
        defer { home.remove() }
        try addMessages(home, count: 4)
        let result = InsightT3ReaderCommand.run(arguments: arguments(home))
        #expect(result.exitCode == 0)
        #expect(result.standardError.isEmpty)
        #expect(result.standardOutput.count == 1)
        let parsed = InsightT3WireResult.parse(try #require(result.standardOutput.first))
        #expect(parsed.outcome == .read)
        #expect(parsed.sessions.map(\.id) == ["t3-thread-0", "t3-thread-1"])
        #expect(parsed.sessions.flatMap(\.events).count == 4)
        #expect(parsed.bytesRead > 0)
    }

    @Test func byteBudgetReachesTheReader() throws {
        let home = InsightFixtureHome()
        defer { home.remove() }
        try addMessages(home, count: 6)
        let full = InsightT3WireResult.parse(InsightT3ReaderCommand.run(arguments: arguments(home)).standardOutput.joined())
        let limited = InsightT3WireResult.parse(
            InsightT3ReaderCommand.run(arguments: arguments(home, budget: full.bytesRead / 2)).standardOutput.joined())
        #expect(limited.sessions.flatMap(\.events).count < full.sessions.flatMap(\.events).count)
    }

    @Test func aMissingDatabaseIsReportedInTheJsonNotAsACrash() {
        let home = InsightFixtureHome()
        defer { home.remove() }
        let result = InsightT3ReaderCommand.run(arguments: arguments(home))
        #expect(result.exitCode == 0)
        #expect(InsightT3WireResult.parse(result.standardOutput.joined()).outcome == .unreadable)
    }

    @Test func aDamagedDatabaseIsReportedInTheJson() throws {
        let home = InsightFixtureHome()
        defer { home.remove() }
        try FileManager.default.createDirectory(atPath: home.path + "/.t3/userdata", withIntermediateDirectories: true)
        try String(repeating: "not a database ", count: 400).write(
            toFile: home.path + "/.t3/userdata/statev2.sqlite", atomically: true, encoding: .utf8)
        let result = InsightT3ReaderCommand.run(arguments: arguments(home))
        #expect(result.exitCode == 0)
        #expect(InsightT3WireResult.parse(result.standardOutput.joined()).outcome == .unreadable)
    }

    @Test func argumentsRoundTrip() throws {
        let request = InsightT3ReadRequest(
            path: "/a b/c;d", since: Date(timeIntervalSince1970: 1_700_000_000), byteBudget: 123, busyTimeoutMilliseconds: 7)
        let parsed = try InsightT3ReadRequest(commandArguments: request.commandArguments)
        #expect(parsed.path == "/a b/c;d")
        #expect(parsed.since == request.since)
        #expect(parsed.byteBudget == 123)
        #expect(parsed.busyTimeoutMilliseconds == 7)
    }

    @Test(arguments: [
        [],
        ["--database", "/x", "--since", "1", "--byte-budget", "1"],
        ["--database", "relative.sqlite", "--since", "1", "--byte-budget", "1", "--busy-timeout", "1"],
        ["--database", "/x", "--since", "abc", "--byte-budget", "1", "--busy-timeout", "1"],
        ["--database", "/x", "--since", "-5", "--byte-budget", "1", "--busy-timeout", "1"],
        ["--database", "/x", "--since", "1", "--byte-budget", "-1", "--busy-timeout", "1"],
        ["--database", "/x", "--since", "1", "--byte-budget", "99999999999", "--busy-timeout", "1"],
        ["--database", "/x", "--since", "1", "--byte-budget", "1", "--busy-timeout", "999999"],
        ["--database", "/x", "--database", "/y", "--since", "1", "--byte-budget", "1", "--busy-timeout", "1"],
        ["--database", "/x", "--since", "1", "--byte-budget", "1", "--busy-timeout", "1", "--extra", "1"],
        ["--database", "/x", "--since", "1", "--byte-budget", "1", "--busy-timeout"],
    ])
    func badArgumentsExitWithAnErrorAndNoOutput(_ arguments: [String]) {
        let result = InsightT3ReaderCommand.run(arguments: arguments)
        #expect(result.exitCode == HelperCLIResult.failure)
        #expect(result.standardOutput.isEmpty)
        #expect(result.standardError.count == 1)
    }

    @Test func errorTextDoesNotEchoControlCharacters() {
        let result = InsightT3ReaderCommand.run(arguments: ["\u{1B}[2J--bad"])
        #expect(!result.standardError.joined().contains("\u{1B}"))
    }
}
