import Testing

@testable import BethCore

struct InsightPrivacyGuardPrecedenceTests {
    private func redact(_ text: String, configuration: PrivacyGuardConfiguration) -> String {
        InsightRedactor.redact(text, configuration: configuration, session: InsightRedactionSession())
    }

    @Test func denyTermsAreMaskedCaseInsensitively() {
        let configuration = PrivacyGuardConfiguration(redactsNames: false, denyTerms: ["Acme Corp", "orion"])
        #expect(redact("ship acme corp and ACME CORP plus Orion", configuration: configuration) == "ship <DENY_1> and <DENY_1> plus <DENY_2>")
    }

    @Test func denyTermsMatchWholeWordsOnly() {
        let configuration = PrivacyGuardConfiguration(redactsNames: false, denyTerms: ["orion"])
        #expect(redact("orionis and reorion and orion.", configuration: configuration) == "orionis and reorion and <DENY_1>.")
    }

    @Test func denyTermsWorkWhenDetectionIsOff() {
        let configuration = PrivacyGuardConfiguration(redactsPersonalData: false, redactsNames: false, denyTerms: ["orion"])
        #expect(redact("orion mail alice@example.com", configuration: configuration) == "<DENY_1> mail alice@example.com")
    }

    @Test func allowTermsSkipPersonalData() {
        let configuration = PrivacyGuardConfiguration(redactsNames: false, allowTerms: ["support@example.com", "203.0.113.42"])
        let text = "support@example.com alice@example.com 203.0.113.42 203.0.113.43"
        #expect(redact(text, configuration: configuration) == "support@example.com <EMAIL_ADDRESS_1> 203.0.113.42 <IP_ADDRESS_1>")
    }

    @Test func allowTermsMatchTheWholeValueOnly() {
        let configuration = PrivacyGuardConfiguration(redactsNames: false, allowTerms: ["example.com"])
        #expect(redact("alice@example.com", configuration: configuration) == "<EMAIL_ADDRESS_1>")
    }

    @Test func denyBeatsAllow() {
        let configuration = PrivacyGuardConfiguration(redactsNames: false, denyTerms: ["orion"], allowTerms: ["orion"])
        #expect(redact("orion", configuration: configuration) == "<DENY_1>")
    }

    @Test func allowTermsNeverSkipSecrets() {
        let token = TestSecrets.githubToken
        let credential = TestSecrets.opaqueCredential
        let configuration = PrivacyGuardConfiguration(allowTerms: [token, credential, "GITHUB_TOKEN", "Bearer", "[hidden]"])
        #expect(redact("deploy with \(token) now", configuration: configuration) == "deploy with [hidden] now")
        #expect(redact("GITHUB_TOKEN=\(token)", configuration: configuration) == "GITHUB_TOKEN=[hidden]")
        #expect(redact("Authorization: Bearer \(credential)", configuration: configuration) == "Authorization: Bearer [hidden]")
        #expect(redact("/Users/example/app/.env.local", configuration: configuration) == "/Users/example/app/[hidden]")
    }

    @Test func secretsStayHiddenWhenDetectionIsOff() {
        let configuration = PrivacyGuardConfiguration(redactsPersonalData: false, redactsNames: false)
        #expect(redact("use \(TestSecrets.githubToken) now", configuration: configuration) == "use [hidden] now")
    }

    @Test func secretsAreHiddenNextToPersonalData() {
        let configuration = PrivacyGuardConfiguration(redactsNames: false)
        let result = redact("alice@example.com sent \(TestSecrets.githubToken) from 203.0.113.42", configuration: configuration)
        #expect(result == "<EMAIL_ADDRESS_1> sent [hidden] from <IP_ADDRESS_1>")
    }

    @Test func redactedTextIsCutAtTheLimitWithoutHalfPlaceholders() {
        let configuration = PrivacyGuardConfiguration(redactsNames: false)
        let padding = String(repeating: "x", count: InsightRedactor.maximumLength - 8)
        let result = redact("\(padding) alice@example.com", configuration: configuration)
        #expect(result == padding)
        #expect(!result.contains("<"))
        let fits = redact("alice@example.com " + String(repeating: "word ", count: 40), configuration: configuration)
        #expect(fits.hasPrefix("<EMAIL_ADDRESS_1> word"))
        #expect(fits.count <= InsightRedactor.maximumLength)
    }

    @Test func storedInsightNeverKeepsPersonalData() {
        let insight = Insight(
            kind: .createSkill, signalKey: "prompt alice@example.com", title: "Skill for alice@example.com",
            evidence: InsightEvidence(
                count: 9, window: .init(start: .distantPast, duration: 1), examples: ["mail alice@example.com", "call 203.0.113.42", "b", "c"]),
            createdAt: .distantPast
        ).sanitized()
        #expect(insight.signalKey == "prompt <EMAIL_ADDRESS_1>")
        #expect(insight.title == "Skill for <EMAIL_ADDRESS_1>")
        #expect(insight.evidence.examples == ["mail <EMAIL_ADDRESS_1>", "call <IP_ADDRESS_1>", "b"])
    }

    @Test func errorLinesKeepStablePlaceholders() {
        let line = InsightErrorLine.first(in: "connect to 203.0.113.42 failed 3 times")
        #expect(line == "connect to <IP_ADDRESS_N> failed N times")
    }
}
