import Foundation
import Testing

@testable import BethCore

struct InsightScenarioRedactionTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let day = 86_400.0
    private let token = TestSecrets.githubToken

    private func sessions(for kind: InsightKind) -> [InsightParsedSession] {
        let offsets = [1.0, 2, 3, 10, 20]
        switch kind {
        case .repeatedWorkflow:
            return offsets.enumerated().map { index, offset in
                makeScenarioSession(
                    id: "w-\(index)",
                    prompts: [
                        ("Deploy using \(token) credentials today", now - offset * day),
                        ("Tag the release branch afterwards", now - offset * day + 60),
                    ])
            }
        case .recurringCorrection:
            return offsets.enumerated().map { index, offset in
                makeScenarioSession(id: "c-\(index)", prompts: [("No, don't use \(token) in the config again", now - offset * day)])
            }
        case .failureGuardrail:
            return offsets.enumerated().map { index, offset in
                let failure = InsightCommandFailure(words: ["make", token], step: token)
                return InsightParsedSession(id: "g-\(index)", events: [InsightSessionEvent(date: now - offset * day, kind: .commandFailure(failure))])
            }
        default:
            return offsets.enumerated().map { index, offset in
                makeScenarioSession(id: "p-\(index)", prompts: [("Review \(token) health status report", now - offset * day)])
            }
        }
    }

    @Test(arguments: [InsightKind.repeatedWorkflow, .recurringCorrection, .failureGuardrail, .periodicCheck])
    func secretNeverReachesAnyStoredField(kind: InsightKind) throws {
        let analysis = InsightAnalyzer.analyze(makeScenarioInput(now: now, sessions: sessions(for: kind)))
        let insight = try #require(analysis.insights.first { $0.kind == kind })
        let visible = ([insight.title, insight.signalKey] + insight.evidence.examples).joined(separator: "\n")
        #expect(!visible.contains(token))
        let paths = BethSupportPaths(directory: NSTemporaryDirectory() + "beth-scenario-redaction-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(atPath: paths.directory) }
        let document = InsightDocument(version: InsightDocument.currentVersion, insights: [insight.sanitized()], skippedProtectedCount: 0)
        try InsightStorage(paths: paths).save(document)
        #expect(try !String(contentsOfFile: paths.insights, encoding: .utf8).contains(token))
        #expect(!InsightPrompt.text(for: insight).contains(token))
        #expect(InsightPrompt.isAllowed(insight))
    }
}
