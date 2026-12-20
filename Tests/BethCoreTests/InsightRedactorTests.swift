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

    @Test func secretNextToPunctuationIsHidden() {
        let token = TestSecrets.githubToken
        for text in ["use (\(token)) now", "\"\(token)\", then", "see [\(token)]", "value: <\(token)>.", "\(token)."] {
            let result = InsightRedactor.redact(text)
            #expect(!result.contains(token))
            #expect(result.contains("[hidden]"))
        }
        #expect(InsightRedactor.redact("use (\(token)) now") == "use ([hidden]) now")
    }

    @Test func keyValueSecretsAreHidden() {
        let token = TestSecrets.githubToken
        #expect(InsightRedactor.redact("GITHUB_TOKEN=\(token) make") == "GITHUB_TOKEN=[hidden] make")
        #expect(InsightRedactor.redact("DB_PASSWORD=\(TestSecrets.opaqueCredential)") == "DB_PASSWORD=[hidden]")
        #expect(InsightRedactor.redact("--api-key=\(TestSecrets.opaqueCredential)") == "--api-key=[hidden]")
        #expect(InsightRedactor.redact("MODE=\(token)") == "MODE=[hidden]")
        #expect(InsightRedactor.redact("MODE=fast") == "MODE=fast")
    }

    @Test func authorizationSchemesHideTheirCredential() {
        let credential = TestSecrets.opaqueCredential
        #expect(InsightRedactor.redact("Authorization: Bearer \(credential)") == "Authorization: Bearer [hidden]")
        #expect(InsightRedactor.redact("Authorization: Basic \(credential)==") == "Authorization: Basic [hidden]")
        #expect(InsightRedactor.redact("header Token \(credential), retry") == "header Token [hidden], retry")
        #expect(InsightRedactor.redact("bearer \(credential)") == "bearer [hidden]")
        #expect(InsightRedactor.redact("the token expired, basic usage fine") == "the token expired, basic usage fine")
    }

    @Test func errorLinesAreRedactedBeforeDigitsBecomeN() {
        let credential = TestSecrets.opaqueCredential
        let line = InsightErrorLine.first(in: "request failed: Bearer \(credential) code 401\nsecond")
        #expect(line == "request failed: Bearer [hidden] code N")
        let keyed = InsightErrorLine.first(in: "API_KEY=\(credential) rejected")
        #expect(keyed == "API_KEY=[hidden] rejected")
        let digitsOnly = InsightErrorLine.first(in: "token \(TestSecrets.githubToken) failed 12 times")
        #expect(digitsOnly == "token [hidden] failed N times")
    }

    @Test func promptWordsNeverKeepSecretsNextToPunctuation() {
        let token = TestSecrets.githubToken
        let words = InsightText.normalizedWords("deploy \"\(token)\" and TOKEN=\(token) with Bearer \(TestSecrets.opaqueCredential) today")
        #expect(words == ["deploy", "and", "with", "bearer", "today"])
        #expect(!words.contains { $0.contains("ghp") })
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
