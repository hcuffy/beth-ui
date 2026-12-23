import Foundation
import Testing

@testable import BethCore

struct MetricKitDiagnosticStoreTests {
    private func makeStore() throws -> (store: MetricKitDiagnosticStore, directory: String) {
        let directory = NSTemporaryDirectory() + "beth-metrickit-" + UUID().uuidString
        return (MetricKitDiagnosticStore(url: URL(fileURLWithPath: directory + "/metrickit-diagnostics.json")), directory)
    }

    private func summary(_ id: String, at seconds: TimeInterval = 1_700_000_000) -> MetricKitDiagnosticSummary {
        MetricKitDiagnosticSummary(
            id: id, kind: .hang, begin: Date(timeIntervalSince1970: seconds), end: Date(timeIntervalSince1970: seconds + 60))
    }

    @Test func savesAndLoadsSummaries() throws {
        let (store, directory) = try makeStore()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        var first = summary("a")
        first.frames = ["Beth +1"]
        #expect(store.append([first]))
        #expect(store.load() == [first])
    }

    @Test func theFileIsPrivate() throws {
        let (store, directory) = try makeStore()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        store.append([summary("a")])
        let attributes = try FileManager.default.attributesOfItem(atPath: directory + "/metrickit-diagnostics.json")
        #expect((attributes[.posixPermissions] as? Int) == 0o600)
        #expect(!FileManager.default.fileExists(atPath: directory + "/metrickit-diagnostics.json.tmp"))
    }

    @Test func aRepeatedDeliveryIsStoredOnce() throws {
        let (store, directory) = try makeStore()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        store.append([summary("a"), summary("a")])
        store.append([summary("a"), summary("b", at: 1_700_000_100)])
        #expect(store.load().map(\.id) == ["a", "b"])
    }

    @Test func keepsOnlyTheNewestSummaries() throws {
        let (store, directory) = try makeStore()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let total = MetricKitDiagnosticStore.summaryLimit + 5
        store.append((0..<total).map { summary("id-\($0)", at: 1_700_000_000 + Double($0)) })
        let loaded = store.load()
        #expect(loaded.count == MetricKitDiagnosticStore.summaryLimit)
        #expect(loaded.first?.id == "id-5")
        #expect(loaded.last?.id == "id-\(total - 1)")
    }

    @Test func aDamagedFileReadsAsEmptyAndIsReplacedByTheNextWrite() throws {
        let (store, directory) = try makeStore()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        try "{ not json".write(toFile: directory + "/metrickit-diagnostics.json", atomically: true, encoding: .utf8)
        #expect(store.load().isEmpty)
        #expect(store.append([summary("a")]))
        #expect(store.load().map(\.id) == ["a"])
    }

    @Test func aFileFromANewerVersionIsNotRead() throws {
        let (store, directory) = try makeStore()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        try "{\"version\":99,\"summaries\":[]}".write(toFile: directory + "/metrickit-diagnostics.json", atomically: true, encoding: .utf8)
        #expect(store.load().isEmpty)
    }

    @Test func clearRemovesTheFile() throws {
        let (store, directory) = try makeStore()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        store.append([summary("a")])
        store.clear()
        #expect(store.load().isEmpty)
    }

    @Test func recorderParsesSanitizesAndPersistsOffTheCaller() async throws {
        let (store, directory) = try makeStore()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let recorder = MetricKitDiagnosticRecorder(store: store)
        let count = await recorder.record(
            payloads: [MetricKitFixtures.hang, Data("garbage".utf8), MetricKitFixtures.crash].map { MetricKitPayload(json: $0) })
        #expect(count == 2)
        #expect(await recorder.summaries().map(\.kind).sorted { $0.rawValue < $1.rawValue } == [.crash, .hang])
        #expect(store.load().count == 2)
        #expect(await recorder.record(payloads: [MetricKitPayload(json: Data("garbage".utf8))]) == 0)
        await recorder.clear()
        #expect(await recorder.summaries().isEmpty)
    }

    @Test func recorderWritesNoUnsanitizedText() async throws {
        let (store, directory) = try makeStore()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let meta = MetricKitFixtures.metadata(["terminationReason": "\"crashed with \(TestSecrets.githubToken) at /Users/exemplar/x\""])
        let data = MetricKitFixtures.payload("\"crashDiagnostics\":[{\"diagnosticMetaData\":\(meta)}]")
        await MetricKitDiagnosticRecorder(store: store).record(payloads: [MetricKitPayload(json: data)])
        let written = try String(contentsOfFile: directory + "/metrickit-diagnostics.json", encoding: .utf8)
        #expect(!written.contains(TestSecrets.githubToken))
        #expect(!written.contains("exemplar"))
    }

    @Test func theSamePayloadDeliveredTwiceKeepsOneEntryWithTheSameId() async throws {
        let (store, directory) = try makeStore()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let recorder = MetricKitDiagnosticRecorder(store: store)
        let begin = Date(timeIntervalSince1970: 1_700_000_000)
        let payload = MetricKitPayload(json: MetricKitFixtures.crash, begin: begin, end: begin + 60)
        await recorder.record(payloads: [payload])
        let first = await recorder.summaries()
        await recorder.record(payloads: [payload])
        await recorder.record(payloads: [MetricKitPayload(json: MetricKitFixtures.crash, begin: begin, end: begin + 60)])
        #expect(await recorder.summaries() == first)
        #expect(first.count == 1)
        #expect(first.first?.begin == begin)
    }

    @Test func theSameTextOnlyPayloadDeliveredTwiceKeepsOneEntry() async throws {
        let (store, directory) = try makeStore()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let recorder = MetricKitDiagnosticRecorder(store: store)
        await recorder.record(payloads: [MetricKitPayload(json: MetricKitFixtures.hang)])
        await recorder.record(payloads: [MetricKitPayload(json: MetricKitFixtures.hang)])
        #expect(await recorder.summaries().count == 1)
    }

    @Test func aFileOverTheLimitIsNotLoaded() throws {
        let (store, directory) = try makeStore()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        let path = directory + "/metrickit-diagnostics.json"
        let padding = String(repeating: " ", count: MetricKitDiagnosticStore.maximumFileBytes + 1)
        try ("{\"version\":1,\"summaries\":[]}" + padding).write(toFile: path, atomically: true, encoding: .utf8)
        #expect(store.load().isEmpty)
    }
}
