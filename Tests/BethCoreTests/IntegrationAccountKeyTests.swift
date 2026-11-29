import Testing

@testable import BethCore

struct IntegrationAccountKeyTests {
    @Test func accountKeysAreUnique() {
        let keys = Set(Integration.allCases.map(\.keychainAccount))
        #expect(keys.count == Integration.allCases.count)
    }

    @Test func everyIntegrationHasTextForTheUser() {
        for integration in Integration.allCases {
            #expect(!integration.displayName.isEmpty)
            #expect(!integration.tokenHint.isEmpty)
        }
    }
}
