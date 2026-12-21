import Foundation
import Testing

@testable import BethCore

struct CrashSanitizerTests {
    private let sanitizer = CrashSanitizer(homeDirectory: CrashReportFixtures.homeDirectory)

    @Test func replacesHomeDirectory() {
        #expect(sanitizer.text("open /Users/example/notes.txt") == "open ~/notes.txt")
        #expect(sanitizer.text("open /Users/e" + "xtra/notes.txt") == "open ~/notes.txt")
    }

    @Test func stripsIdentifiers() {
        let text = sanitizer.text("crashReporterKey: \(CrashReportFixtures.reporterKey) on Mac16,1 \(CrashReportFixtures.sleepWakeId)")

        #expect(!text.contains(CrashReportFixtures.reporterKey))
        #expect(!text.contains(CrashReportFixtures.sleepWakeId))
        #expect(!text.contains("Mac16,1"))
        #expect(!text.contains("crashReporterKey"))
    }

    @Test(arguments: [TestSecrets.githubToken, TestSecrets.opaqueCredential + TestSecrets.opaqueCredential + TestSecrets.opaqueCredential])
    func redactsSecretLikeText(_ secret: String) {
        #expect(sanitizer.text("Beth  load(\(secret))") == CrashSanitizer.redaction)
    }

    @Test func keepsLongSwiftSymbols() {
        let frame = "Beth  closure #1 in InsightT3SessionReader.readSessions(at:)"

        #expect(sanitizer.text(frame) == frame)
    }

    @Test func copyTextHasNoPrivateValues() throws {
        let report = CrashReportFixtures.Report(indicator: "failed at /Users/example/x for \(TestSecrets.githubToken)")
        let summary = try #require(IpsParser(sanitizer: sanitizer).parse(CrashReportFixtures.data(report)))

        for hidden in [
            "/Users/", TestSecrets.githubToken, CrashReportFixtures.reporterKey, CrashReportFixtures.sleepWakeId, "Mac16,1",
            summary.incidentId,
        ] {
            #expect(!summary.copyText.contains(hidden))
        }
        #expect(summary.copyText.contains("Feature: Slack"))
    }

    @Test func copyTextSanitizesUnsanitizedSummary() {
        let summary = CrashSummary(
            identity: .init(incidentId: "incident", timestamp: Date(timeIntervalSince1970: 0), appVersion: "1.0.0"),
            failure: .init(exceptionType: "EXC_CRASH", signal: "SIGABRT"), trace: .init(frames: [TestSecrets.githubToken]))

        #expect(!summary.copyText.contains(TestSecrets.githubToken))
    }
}
