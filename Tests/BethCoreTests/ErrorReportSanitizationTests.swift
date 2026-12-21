import Foundation
import Testing

@testable import BethCore

struct ErrorReportSanitizationTests {
    private let secret = "ghp_" + String(repeating: "a1B2", count: 9)

    private func report(_ content: ErrorReport.Content) -> ErrorReport {
        let occurrence = ErrorReport.Occurrence(occurredAt: Date(timeIntervalSince1970: 0), appVersion: "1.0.0", osVersion: "26.0")
        return ErrorReport(feature: .slack, content: content, occurrence: occurrence)
    }

    @Test func stripsControlCharacters() {
        let result = report(.init(title: "Sync\nfailed\u{1B}", message: "bad\u{202E} reply\u{07}", detail: "line\u{0}\nnext"))
        #expect(result.title == "Sync failed")
        #expect(result.message == "bad reply")
        #expect(result.detail == "line\nnext")
    }

    @Test func blanksFieldsThatHoldASecret() {
        let result = report(.init(title: "Failed \(secret)", message: "Token \(secret) rejected", detail: "Bearer \(secret)"))
        #expect(result.title.isEmpty)
        #expect(result.message.isEmpty)
        #expect(result.detail.isEmpty)
        #expect(!result.copyText.contains(secret))
    }

    @Test func findsASecretSplitByInvisibleCharacters() {
        let hidden = secret.prefix(3) + "\u{200B}" + secret.dropFirst(3)
        #expect(report(.init(title: "Failed", message: String(hidden))).message.isEmpty)
    }

    @Test func copyTextIsPlainAndSkipsEmptySections() {
        var result = report(.init(title: "Sync failed", message: "Server did not answer."))
        result.repeatCount = 3
        let expected = """
            Sync failed
            Feature: Slack
            Time: 1970-01-01T00:00:00Z
            Beth: 1.0.0
            macOS: 26.0
            Repeated: 3 times

            Server did not answer.
            """
        #expect(result.copyText == expected)
    }
}
