import Testing

@testable import BethCore

struct ClaudeModelCatalogTests {
    @Test func everyRoleDefaultIsInTheCatalog() {
        for role in ModelRole.allCases {
            #expect(ClaudeModel.named(role.defaultModelId) != nil)
        }
    }

    @Test func catalogIdsAreUnique() {
        let ids = ClaudeModel.catalog.map(\.id)
        #expect(Set(ids).count == ids.count)
    }

    @Test func unknownIdFallsBackToTheId() {
        #expect(ClaudeModel.displayName(for: "my-custom-model") == "my-custom-model")
        #expect(ClaudeModel.displayName(for: "claude-opus-5-5") == "Opus 5.5")
    }
}
