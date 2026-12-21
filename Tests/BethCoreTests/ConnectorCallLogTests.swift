import Foundation
import Testing

@testable import BethCore

@MainActor
struct ConnectorCallLogTests {
    private func makeStorage() -> (ConnectorCallLogStorage, String) {
        let directory = "/tmp/bt-log-\(UUID().uuidString.prefix(8))"
        return (ConnectorCallLogStorage(paths: BethSupportPaths(directory: directory)), directory)
    }

    private func permissions(_ path: String) throws -> Int {
        try #require(FileManager.default.attributesOfItem(atPath: path)[.posixPermissions] as? Int)
    }

    @Test func recordsPersistsAndReloads() async throws {
        let (storage, directory) = makeStorage()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let log = ConnectorCallLog(storage: storage).loaded()
        log.record(tool: "list_today", outcome: .allowed)
        log.record(tool: "-", outcome: .rejectedAuth)
        await log.flush()
        #expect(ConnectorCallLog(storage: storage).loaded().entries.map(\.outcome) == [.allowed, .rejectedAuth])
        #expect(try permissions(directory) == 0o700)
        #expect(try permissions(directory + "/connector-log.json") == 0o600)
    }

    @Test func keepsOnlyTheLastFiveHundred() async throws {
        let (storage, directory) = makeStorage()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let log = ConnectorCallLog(storage: storage).loaded()
        for index in 0..<520 { log.record(tool: "tool-\(index)", outcome: .allowed) }
        await log.flush()
        #expect(log.entries.count == 500)
        #expect(log.entries.first?.tool == "tool-20")
        #expect(storage.load().count == 500)
    }

    @Test func fileHoldsOnlyVersionTimeToolAndOutcome() async throws {
        let (storage, directory) = makeStorage()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let log = ConnectorCallLog(storage: storage).loaded()
        log.record(tool: "get_agent_status", outcome: .error)
        await log.flush()
        let data = try #require(FileManager.default.contents(atPath: directory + "/connector-log.json"))
        let root = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(Set(root.keys) == ["version", "entries"])
        #expect(root["version"] as? Int == 1)
        let entry = try #require((root["entries"] as? [[String: Any]])?.first)
        #expect(Set(entry.keys) == ["id", "time", "tool", "outcome"])
        #expect(entry["outcome"] as? String == "error")
    }

    @Test func clearEmptiesTheFileAndNewerVersionsAreIgnored() async throws {
        let (storage, directory) = makeStorage()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let log = ConnectorCallLog(storage: storage).loaded()
        log.record(tool: "list_today", outcome: .allowed)
        log.clear()
        await log.flush()
        #expect(log.entries.isEmpty)
        #expect(storage.load().isEmpty)
        try Data("{\"version\":99,\"entries\":[]}".utf8).write(to: URL(fileURLWithPath: directory + "/connector-log.json"))
        #expect(storage.load().isEmpty)
    }

    @Test func allOutcomesUseTheDocumentedNames() {
        #expect(
            ConnectorCallOutcome.allCases.map(\.rawValue) == [
                "allowed", "rejected-auth", "rejected-origin", "rate-limited", "rejected-by-user", "timed-out", "not-shown", "error",
            ])
    }

    @Test func rejectionsAreCoalescedIntoOneEntryPerOutcomeWithACount() async throws {
        let (storage, directory) = makeStorage()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let log = ConnectorCallLog(storage: storage, saveInterval: .seconds(60))
        for _ in 0..<1000 { log.record(tool: "-", outcome: .rateLimited) }
        for _ in 0..<5 { log.record(tool: "-", outcome: .rejectedAuth) }
        #expect(log.entries.isEmpty)
        await log.flush()
        #expect(log.entries.map(\.outcome) == [.rejectedAuth, .rateLimited])
        #expect(log.entries.map(\.count) == [5, 1000])
        for _ in 0..<10 { log.record(tool: "-", outcome: .rateLimited) }
        await log.flush()
        #expect(log.entries.count == 2)
        #expect(log.entries.last?.count == 1010)
        #expect(storage.load().last?.count == 1010)
    }

    @Test func realCallsAreNotCoalescedAndKeepNoCount() async throws {
        let (storage, directory) = makeStorage()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let log = ConnectorCallLog(storage: storage, saveInterval: .seconds(60))
        log.record(tool: "list_today", outcome: .allowed)
        log.record(tool: "list_today", outcome: .allowed)
        await log.flush()
        #expect(log.entries.map(\.count) == [nil, nil])
    }

    @Test func savesAreDebouncedAndFlushWritesTheRest() async throws {
        let (storage, directory) = makeStorage()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let log = ConnectorCallLog(storage: storage, saveInterval: .seconds(60))
        log.record(tool: "list_today", outcome: .allowed)
        #expect(storage.load().isEmpty)
        await log.flush()
        #expect(storage.load().count == 1)
        let quick = ConnectorCallLog(storage: storage, saveInterval: .milliseconds(50))
        quick.record(tool: "get_agent_status", outcome: .allowed)
        #expect(await waitUntil { storage.load().count == 2 })
    }

    @Test func oldFilesWithoutCountsStillLoad() throws {
        let (storage, directory) = makeStorage()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        let json =
            "{\"version\":1,\"entries\":[{\"id\":\"\(UUID().uuidString)\",\"time\":\"2026-01-01T00:00:00Z\",\"tool\":\"-\",\"outcome\":\"rejected-auth\"}]}"
        try Data(json.utf8).write(to: URL(fileURLWithPath: directory + "/connector-log.json"))
        #expect(storage.load().first?.count == nil)
        #expect(storage.load().count == 1)
    }
}
