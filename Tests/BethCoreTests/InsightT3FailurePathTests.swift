import Foundation
import SQLite3
import Testing

@testable import BethCore

struct InsightT3FailurePathTests {
    private func databasePath(_ home: InsightFixtureHome) -> String { home.path + "/.t3/userdata/statev2.sqlite" }

    private func request(_ home: InsightFixtureHome, budget: Int = 1_000_000) -> InsightT3ReadRequest {
        InsightT3ReadRequest(path: databasePath(home), since: home.now - 30 * 86_400, byteBudget: budget, busyTimeoutMilliseconds: 10)
    }

    private func addMessages(_ home: InsightFixtureHome, count: Int) throws {
        try home.addT3Messages(
            (0..<count).map { ("thread-\($0 % 2)", "A real question number \($0) about the build", home.hoursAgo(Double($0) + 1), "user") })
    }

    @Test func corruptDatabaseIsReportedAsUnreadable() throws {
        let home = InsightFixtureHome()
        defer { home.remove() }
        try FileManager.default.createDirectory(atPath: home.path + "/.t3/userdata", withIntermediateDirectories: true)
        try String(repeating: "not a database ", count: 400).write(toFile: databasePath(home), atomically: true, encoding: .utf8)
        let result = InsightT3SessionReader().read(request(home))
        #expect(result.outcome == .unreadable)
        #expect(result.sessions.isEmpty)
    }

    @Test func missingTableIsReportedAsUnreadable() throws {
        let home = InsightFixtureHome()
        defer { home.remove() }
        try addMessages(home, count: 1)
        var database: OpaquePointer?
        #expect(sqlite3_open(databasePath(home), &database) == SQLITE_OK)
        sqlite3_exec(database, "DROP TABLE orchestration_v2_projection_messages", nil, nil, nil)
        sqlite3_close(database)
        #expect(InsightT3SessionReader().read(request(home)).outcome == .unreadable)
    }

    @Test func lockedDatabaseIsReportedAsBusyNotEmpty() throws {
        let home = InsightFixtureHome()
        defer { home.remove() }
        try addMessages(home, count: 2)
        var holder: OpaquePointer?
        #expect(sqlite3_open(databasePath(home), &holder) == SQLITE_OK)
        defer { sqlite3_close(holder) }
        #expect(sqlite3_exec(holder, "BEGIN EXCLUSIVE", nil, nil, nil) == SQLITE_OK)
        let result = InsightT3SessionReader().read(request(home))
        #expect(result.outcome == .busy)
        #expect(result.sessions.isEmpty)
        sqlite3_exec(holder, "ROLLBACK", nil, nil, nil)
        #expect(InsightT3SessionReader().read(request(home)).outcome == .read)
    }

    @Test func byteBudgetStopsTheRowLoop() throws {
        let home = InsightFixtureHome()
        defer { home.remove() }
        try addMessages(home, count: 6)
        let all = InsightT3SessionReader().read(request(home))
        #expect(all.sessions.flatMap(\.events).count == 6)
        let limited = InsightT3SessionReader().read(request(home, budget: all.bytesRead / 2))
        #expect(limited.bytesRead <= all.bytesRead / 2)
        #expect(limited.sessions.flatMap(\.events).count < 6)
        #expect(!limited.sessions.isEmpty)
    }

    @Test func cancelledTaskReadsNothing() async throws {
        let home = InsightFixtureHome()
        defer { home.remove() }
        try addMessages(home, count: 3)
        let readRequest = request(home)
        let task = Task {
            while !Task.isCancelled { await Task.yield() }
            return InsightT3SessionReader().read(readRequest)
        }
        task.cancel()
        #expect(await task.value.sessions.isEmpty)
    }

    @Test func pathWithSpacesAndSpecialCharactersIsOpened() throws {
        let home = InsightFixtureHome()
        defer { home.remove() }
        let base = home.path + "/my data #1 ?x"
        try home.addT3Messages([("thread", "A real question about the build", home.hoursAgo(1), "user")], under: base)
        let readRequest = InsightT3ReadRequest(path: base + "/.t3/userdata/statev2.sqlite", since: home.now - 86_400, byteBudget: 10_000)
        let result = InsightT3SessionReader().read(readRequest)
        #expect(result.outcome == .read)
        #expect(result.sessions.count == 1)
        #expect(InsightT3SessionReader.readOnlyURI(for: "/a b/c?d#e")?.hasSuffix("?mode=ro") == true)
        #expect(InsightT3SessionReader.readOnlyURI(for: "/a b/c?d#e")?.contains("?d") == false)
    }

    @Test func noiseAndBlankMessagesAreDropped() throws {
        let home = InsightFixtureHome()
        defer { home.remove() }
        try home.addT3Messages([
            ("thread", "   ", home.hoursAgo(3), "user"),
            ("thread", "<system-reminder>background note</system-reminder>", home.hoursAgo(2), "user"),
            ("thread", "A real question about the build", home.hoursAgo(1), "user"),
        ])
        let events = InsightT3SessionReader().read(request(home)).sessions.flatMap(\.events)
        #expect(events.map(\.kind) == [.prompt("A real question about the build")])
    }

    @Test func readerNeverWritesToTheDatabase() throws {
        let home = InsightFixtureHome()
        defer { home.remove() }
        try addMessages(home, count: 2)
        let before = try Data(contentsOf: URL(fileURLWithPath: databasePath(home)))
        _ = InsightT3SessionReader().read(request(home))
        #expect(try Data(contentsOf: URL(fileURLWithPath: databasePath(home))) == before)
    }
}
