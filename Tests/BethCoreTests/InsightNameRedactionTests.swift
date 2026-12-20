import Testing

@testable import BethCore

struct InsightNameRedactionTests {
    private func redact(_ text: String, names: Bool = true, allow: [String] = []) -> String {
        let configuration = PrivacyGuardConfiguration(redactsNames: names, allowTerms: allow)
        return InsightPIIRedactor(configuration: configuration).redact(text, session: InsightRedactionSession())
    }

    @Test func personNamesBecomePlaceholders() {
        #expect(redact("Ask John Smith about the plan") == "Ask <PERSON_1> about the plan")
        #expect(redact("Alice's bug is fixed") == "<PERSON_1>'s bug is fixed")
    }

    @Test func placeNamesBecomePlaceholders() {
        #expect(redact("Fix the bug in Berlin office") == "Fix the bug in <LOCATION_1> office")
        #expect(redact("Deploy to Tokyo and Sydney") == "Deploy to <LOCATION_1> and <LOCATION_2>")
    }

    @Test func peopleAndPlacesShareOneSession() {
        let session = InsightRedactionSession()
        let redactor = InsightPIIRedactor(configuration: PrivacyGuardConfiguration())
        #expect(
            redactor.redact("Meet Maria Garcia in Paris", session: session) == "Meet <PERSON_1> in <LOCATION_1>")
        #expect(
            redactor.redact("Maria Garcia left Paris for Tokyo", session: session) == "<PERSON_1> left <LOCATION_1> for <LOCATION_2>")
    }

    @Test func nameSwitchTurnsNameDetectionOff() {
        let text = "Meet Maria Garcia in Paris"
        #expect(redact(text, names: false) == text)
    }

    @Test func codeIdentifiersAndPathsAreNeverNames() {
        let texts = [
            "Review Sources/Berlin/ParisView.swift", "john_smith and JohnSmith and berlinOffice", "Open Berlin.swift", "call Tokyo::Office",
            "run Paris->Tokyo",
            "Swift Package Manager on Xcode", "Ask Claude Code to Open Cursor", "set Self and None and True", "see Berlin2 and 3Paris",
            "BERLIN and PARIS",
        ]
        for text in texts {
            #expect(redact(text) == text)
        }
    }

    @Test func lowercaseTextIsNotScanned() {
        #expect(redact("ask john smith about berlin") == "ask john smith about berlin")
    }

    @Test func allowTermsSkipNameRedaction() {
        #expect(redact("Fix the bug in Berlin office", allow: ["Berlin"]) == "Fix the bug in Berlin office")
        #expect(redact("Fix the bug in Berlin office", allow: ["berlin"]) == "Fix the bug in Berlin office")
        #expect(redact("Meet Maria Garcia in Paris", allow: ["Paris"]) == "Meet <PERSON_1> in Paris")
    }

    @Test func placeholdersAreNotRedactedAgain() {
        let once = redact("Meet Maria Garcia in Paris")
        #expect(redact(once) == once)
    }
}
