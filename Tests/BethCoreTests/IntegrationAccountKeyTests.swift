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

struct IntegrationTokenHintTests {
    @Test func githubHintNamesNotificationsAndWriteAccess() {
        let hint = Integration.github.tokenHint
        #expect(hint.contains("notifications scope"))
        #expect(hint.contains("Issues read and write"))
    }

    @Test func gitlabHintNamesTheWriteScope() {
        #expect(Integration.gitlab.tokenHint.contains("read_api"))
        #expect(Integration.gitlab.tokenHint.contains("api scope"))
    }

    @Test func slackHintNamesChatWriteForFocusAutoReply() {
        #expect(Integration.slack.tokenHint.contains("chat:write"))
        #expect(Integration.slack.tokenHint.contains("im:write"))
    }
}
