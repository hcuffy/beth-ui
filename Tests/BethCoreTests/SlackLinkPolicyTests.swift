import Foundation
import Testing

@testable import BethCore

struct SlackLinkPolicyTests {
    @Test func channelLinkHasTeamAndChannel() {
        #expect(SlackLinkPolicy.channelLink(teamId: "T000", channelId: "C000")?.absoluteString == "slack://channel?team=T000&id=C000")
    }

    @Test func channelLinkRejectsOddIdentifiers() {
        #expect(SlackLinkPolicy.channelLink(teamId: "T000", channelId: "C0&x=1") == nil)
        #expect(SlackLinkPolicy.channelLink(teamId: "", channelId: "C000") == nil)
        #expect(SlackLinkPolicy.channelLink(teamId: "t000", channelId: "C000") == nil)
    }

    @Test func permalinksNeedHttpsAndASlackSubdomain() {
        #expect(SlackLinkPolicy.permalink("https://example.slack.com/archives/C000/p1") != nil)
        #expect(SlackLinkPolicy.permalink("https://EXAMPLE.Slack.com/archives/C000/p1") != nil)
        #expect(SlackLinkPolicy.permalink("http://example.slack.com/archives/C000/p1") == nil)
        #expect(SlackLinkPolicy.permalink("https://slack.com/archives") == nil)
        #expect(SlackLinkPolicy.permalink("https://example.slack.com.evil.example.com/x") == nil)
        #expect(SlackLinkPolicy.permalink("https://evilslack.com/x") == nil)
        #expect(SlackLinkPolicy.permalink("https://user@example.slack.com/x") == nil)
        #expect(SlackLinkPolicy.permalink("https://example.slack.com:8443/x") == nil)
        #expect(SlackLinkPolicy.permalink("file:///etc/passwd") == nil)
        #expect(SlackLinkPolicy.permalink("javascript:alert(1)") == nil)
    }

    @Test func openableAcceptsOnlyPermalinksAndChannelLinks() throws {
        #expect(SlackLinkPolicy.openable(try #require(URL(string: "slack://channel?team=T000&id=D000"))) != nil)
        #expect(SlackLinkPolicy.openable(try #require(URL(string: "https://example.slack.com/archives/C000/p1"))) != nil)
        #expect(SlackLinkPolicy.openable(try #require(URL(string: "slack://open"))) == nil)
        #expect(SlackLinkPolicy.openable(try #require(URL(string: "slack://channel?team=x&id=C000"))) == nil)
        #expect(SlackLinkPolicy.openable(try #require(URL(string: "https://example.com/"))) == nil)
        #expect(SlackLinkPolicy.openable(try #require(URL(string: "file:///etc/passwd"))) == nil)
    }
}
