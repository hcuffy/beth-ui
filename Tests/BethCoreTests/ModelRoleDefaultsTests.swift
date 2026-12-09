import Testing

@testable import BethCore

struct ModelRoleDefaultsTests {
    @Test func rolesAreSessionAndBackground() {
        #expect(ModelRole.allCases == [.session, .background])
    }

    @Test func everyRoleHasANameAndAPurpose() {
        for role in ModelRole.allCases {
            #expect(!role.roleName.isEmpty)
            #expect(!role.purpose.isEmpty)
        }
    }

    @Test func defaultLabelsAreShownForNoModel() {
        #expect(ClaudeModel.launchLabel(for: nil) == "Claude Code default")
        #expect(ClaudeModel.launchLabel(for: "claude-opus-5-5") == "claude-opus-5-5")
        #expect(ClaudeModel.displayName(for: nil) == "Claude Code default")
    }
}
