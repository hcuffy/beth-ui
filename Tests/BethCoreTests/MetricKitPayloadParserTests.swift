import Foundation
import Testing

@testable import BethCore

struct MetricKitPayloadParserTests {
    private let parser = MetricKitPayloadParser(
        sanitizer: CrashSanitizer(homeDirectory: "/Users/example"), now: { Date(timeIntervalSince1970: 1_800_000_000) })

    @Test func readsAHang() throws {
        let summary = try #require(parser.summaries(from: MetricKitFixtures.hang).first)
        #expect(summary.kind == .hang)
        #expect(summary.durationSeconds == 3.5)
        #expect(summary.appVersion == "0.1.0")
        #expect(summary.osVersion == "macOS 26.0 (25A1)")
        #expect(summary.begin == Date(timeIntervalSince1970: 1_797_760_800))
        #expect(summary.end == summary.begin + 86_400)
        #expect(summary.detail == "Hang, 3.5 s")
    }

    @Test func readsACrash() throws {
        let summary = try #require(parser.summaries(from: MetricKitFixtures.crash).first)
        #expect(summary.kind == .crash)
        #expect(summary.exceptionType == "1")
        #expect(summary.signal == "11")
        #expect(summary.termination == "Namespace SIGNAL, Code 11")
        #expect(summary.detail == "Crash, exception 1, signal 11")
    }

    @Test func readsEveryKindInOnePayload() {
        let summaries = parser.summaries(from: MetricKitFixtures.everyKind)
        #expect(Set(summaries.map(\.kind)) == Set(MetricKitDiagnosticKind.allCases))
        #expect(summaries.first { $0.kind == .cpuException }?.measurements == ["CPU 12 sec", "sampled 15 sec"])
        #expect(summaries.first { $0.kind == .diskWriteException }?.measurements == ["writes 1.5 GB"])
        #expect(summaries.first { $0.kind == .appLaunch }?.durationSeconds == 4.5)
        #expect(Set(summaries.map(\.id)).count == summaries.count)
    }

    @Test func framesFollowTheHeaviestPathOfTheAttributedThread() throws {
        let summary = try #require(parser.summaries(from: MetricKitFixtures.hang).first)
        #expect(summary.frames == ["Beth +100", "SQLite +300"])
    }

    @Test func framesAreBounded() throws {
        var deepest = MetricKitFixtures.frame("Leaf", offset: 1, samples: 1)
        for depth in 0..<100 { deepest = MetricKitFixtures.frame("Frame\(depth)", offset: depth, samples: 1, children: [deepest]) }
        let tree = MetricKitFixtures.tree(roots: [deepest])
        let data = MetricKitFixtures.payload("\"hangDiagnostics\":[{\"callStackTree\":\(tree),\"diagnosticMetaData\":{}}]")
        #expect(try #require(parser.summaries(from: data).first).frames.count == MetricKitPayloadParser.maximumFrames)
    }

    @Test func eachKindIsBounded() {
        let entry = "{\"diagnosticMetaData\":{\"signal\":\"9\"}}"
        let entries = (0..<(MetricKitPayloadParser.maximumDiagnosticsPerKind + 10)).map { _ in entry }.joined(separator: ",")
        let data = MetricKitFixtures.payload("\"crashDiagnostics\":[\(entries)]")
        #expect(parser.summaries(from: data).count == MetricKitPayloadParser.maximumDiagnosticsPerKind)
    }

    @Test func keepsNoDeviceOrBundleIdentifiers() throws {
        let summary = try #require(parser.summaries(from: MetricKitFixtures.hang).first)
        let text = String(decoding: try JSONEncoder().encode(summary), as: UTF8.self)
        for hidden in ["Mac16,1", "io.example.secret", "4A2C0A5E", "bundleIdentifier", "deviceType"] {
            #expect(!text.contains(hidden))
        }
    }

    @Test func sanitizesPathsAndSecretsInText() throws {
        let secret = TestSecrets.githubToken
        let meta = MetricKitFixtures.metadata([
            "terminationReason": "\"failed at /Users/example/Documents/x and \(secret)\"", "osVersion": "\"/Users/exemplar/os\"",
        ])
        let data = MetricKitFixtures.payload("\"crashDiagnostics\":[{\"diagnosticMetaData\":\(meta)}]")
        let summary = try #require(parser.summaries(from: data).first)
        #expect(summary.termination == CrashSanitizer.redaction)
        #expect(summary.osVersion == "~/os")
        #expect(!String(decoding: try JSONEncoder().encode(summary), as: UTF8.self).contains("exemplar"))
    }

    @Test func dropsMeasurementsThatLookLikeFreeText() throws {
        let meta = MetricKitFixtures.metadata(["totalCPUTime": "\"/Users/exemplar/secret/path\"", "writesCaused": "\"1 GB\""])
        let data = MetricKitFixtures.payload("\"cpuExceptionDiagnostics\":[{\"diagnosticMetaData\":\(meta)}]")
        #expect(try #require(parser.summaries(from: data).first).measurements == ["writes 1 GB"])
    }

    @Test func clipsLongFields() throws {
        let meta = MetricKitFixtures.metadata(["terminationReason": "\"\(String(repeating: "ab ", count: 500))\""])
        let data = MetricKitFixtures.payload("\"crashDiagnostics\":[{\"diagnosticMetaData\":\(meta)}]")
        #expect(try #require(parser.summaries(from: data).first).termination.count <= MetricKitPayloadParser.maximumFieldLength)
    }

    @Test func missingTimestampsUseTheReceiveTime() throws {
        let data = Data("{\"crashDiagnostics\":[{\"diagnosticMetaData\":{}}]}".utf8)
        let summary = try #require(parser.summaries(from: data).first)
        #expect(summary.begin == Date(timeIntervalSince1970: 1_800_000_000))
    }

    @Test func theSamePayloadGivesTheSameIds() {
        #expect(parser.summaries(from: MetricKitFixtures.crash).map(\.id) == parser.summaries(from: MetricKitFixtures.crash).map(\.id))
        #expect(parser.summaries(from: MetricKitFixtures.crash).map(\.id) != parser.summaries(from: MetricKitFixtures.hang).map(\.id))
    }

    @Test(arguments: ["", "nope", "[]", "null", "{\"hangDiagnostics\":5}", "{\"hangDiagnostics\":[1,\"x\",null]}", "{\"crashDiagnostics\":[{}]"])
    func malformedPayloadsGiveNothing(_ text: String) {
        #expect(parser.summaries(from: Data(text.utf8)).isEmpty)
    }

    @Test func aPayloadOverTheLimitIsIgnored() {
        let data = Data(repeating: 0x20, count: MetricKitPayloadParser.maximumPayloadBytes + 1)
        #expect(parser.summaries(from: data).isEmpty)
    }
}
