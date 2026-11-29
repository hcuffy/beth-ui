import Testing

@testable import BethCore

struct ModelRoleDefaultsTests {
    @Test func defaultModelIds() {
        #expect(ModelRole.advisor.defaultModelId == "claude-opus-5-5")
        #expect(ModelRole.worker.defaultModelId == "claude-sonnet-5-5")
        #expect(ModelRole.bulk.defaultModelId == "claude-haiku-5-5")
        #expect(ModelRole.escalation.defaultModelId == "claude-fable-5-2")
    }

    @Test func displayNames() {
        #expect(ModelRole.advisor.displayName == "Opus 5.5")
        #expect(ModelRole.worker.displayName == "Sonnet 5.5")
        #expect(ModelRole.bulk.displayName == "Haiku 5.5")
        #expect(ModelRole.escalation.displayName == "Fable 5.2")
    }

    @Test func everyRoleHasAPurpose() {
        for role in ModelRole.allCases {
            #expect(!role.purpose.isEmpty)
        }
    }
}
