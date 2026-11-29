import Foundation
import Testing

@testable import BethCore

struct InsightPromptTests {
    private let now = Date(timeIntervalSince1970: 2_000_000)

    private func makeInsight(_ kind: InsightKind, examples: [String] = ["write release notes"]) -> Insight {
        Insight(
            kind: kind, signalKey: "key", title: "Write release notes",
            evidence: InsightEvidence(count: 9, window: DateInterval(start: now - 604_800, end: now), examples: examples), createdAt: now)
    }

    @Test func createSkillPromptDescribesSuggestion() {
        let text = InsightPrompt.text(for: makeInsight(.createSkill))
        #expect(text.contains("Draft a Claude Code skill (SKILL.md)"))
        #expect(text.contains("Seen 9 times in 7 days"))
        #expect(text.contains("- write release notes"))
        #expect(text.contains("Do not apply"))
        #expect(text.contains("counts and short labels"))
    }

    @Test func everyKindHasATask() {
        for kind in InsightKind.allCases {
            let text = InsightPrompt.text(for: makeInsight(kind))
            #expect(text.contains(kind.title))
            #expect(text.count > 200)
        }
    }

    @Test func secretLikeContentIsRefused() {
        let token = TestSecrets.githubToken
        #expect(!InsightPrompt.isAllowed(makeInsight(.createSkill, examples: ["use \(token) here"])))
        #expect(InsightPrompt.isAllowed(makeInsight(.createSkill)))
    }
}
