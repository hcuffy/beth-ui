import Testing

@testable import BethCore

struct InsightRedactorTests {
    @Test func tokenWordsAreHidden() {
        let result = InsightRedactor.redact("deploy with \(TestSecrets.githubToken) now")
        #expect(result == "deploy with [hidden] now")
        #expect(!result.contains(TestSecrets.githubToken))
    }

    @Test func tokenInsideAPathIsHidden() {
        let result = InsightRedactor.redact("/Users/example/\(TestSecrets.githubToken)/notes.md")
        #expect(!result.contains(TestSecrets.githubToken))
        #expect(result.contains("[hidden]"))
        #expect(result.hasSuffix("/notes.md"))
    }

    @Test func protectedPathComponentIsHidden() {
        #expect(InsightRedactor.redact("/Users/example/app/.env.local") == "/Users/example/app/[hidden]")
        #expect(InsightRedactor.redact("/Users/example/app/Sources/main.swift") == "/Users/example/app/Sources/main.swift")
    }

    @Test func textBecomesOneLineAndIsCapped() {
        let result = InsightRedactor.redact("first line\nsecond\tline\u{0007}")
        #expect(result == "first line second line")
        let long = InsightRedactor.redact(String(repeating: "word ", count: 60))
        #expect(long.count <= InsightRedactor.maximumLength)
    }

    @Test func storedInsightNeverKeepsTheToken() {
        let insight = Insight(
            kind: .createSkill, signalKey: "prompt \(TestSecrets.githubToken)", title: "Skill for \(TestSecrets.githubToken)",
            evidence: InsightEvidence(
                count: 9, window: .init(start: .distantPast, duration: 1), examples: ["a \(TestSecrets.githubToken)", "b", "c", "d"]),
            createdAt: .distantPast
        ).sanitized()
        #expect(!insight.title.contains(TestSecrets.githubToken))
        #expect(!insight.signalKey.contains(TestSecrets.githubToken))
        #expect(insight.evidence.examples.count == 3)
        #expect(insight.evidence.examples.allSatisfy { !$0.contains(TestSecrets.githubToken) })
    }
}
