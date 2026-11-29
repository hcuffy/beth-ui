import Foundation
import Testing

@testable import BethCore

struct MeetingLinkExtractorTests {
    private func link(_ text: String) -> String? {
        MeetingLinkExtractor.firstLink(inText: text)?.absoluteString
    }

    @Test func teamsMeetupJoin() {
        let text = "Join <https://teams.microsoft.com/l/meetup-join/19%3ameeting_abc%40thread.v2/0?context=x> now"
        #expect(link(text) == "https://teams.microsoft.com/l/meetup-join/19%3ameeting_abc%40thread.v2/0?context=x")
    }

    @Test func teamsLive() {
        #expect(link("https://teams.live.com/meet/9876543210?p=abc") == "https://teams.live.com/meet/9876543210?p=abc")
    }

    @Test func googleMeet() {
        #expect(link("Link: https://meet.google.com/abc-defg-hij.") == "https://meet.google.com/abc-defg-hij")
        #expect(link("https://meet.google.com/landing") == nil)
    }

    @Test func zoomWebAndApp() {
        #expect(link("https://example.zoom.us/j/123456789?pwd=abc") == "https://example.zoom.us/j/123456789?pwd=abc")
        #expect(link("zoommtg://example.zoom.us/join?confno=123456789") == "zoommtg://example.zoom.us/join?confno=123456789")
        #expect(link("https://zoom.us/pricing") == nil)
    }

    @Test func webexSlackAndAround() {
        #expect(link("https://example.webex.com/meet/room") == "https://example.webex.com/meet/room")
        #expect(link("https://app.slack.com/huddle/T123/C456") == "https://app.slack.com/huddle/T123/C456")
        #expect(link("https://around.co/r/room") == "https://around.co/r/room")
    }

    @Test func teamsAppScheme() {
        #expect(link("msteams://teams.microsoft.com/l/meetup-join/abc") == "msteams://teams.microsoft.com/l/meetup-join/abc")
        #expect(link("msteams://evil.example.com/l/meetup-join/abc") == nil)
    }

    @Test func rejectsPlainHttpAndOtherSchemes() {
        #expect(link("http://meet.google.com/abc-defg-hij") == nil)
        #expect(link("ftp://meet.google.com/abc-defg-hij") == nil)
        #expect(link("file:///tmp/zoom.us/j/1") == nil)
    }

    @Test func rejectsLookalikeHostsAndUserInfo() {
        #expect(link("https://zoom.us.example.com/j/123") == nil)
        #expect(link("https://notzoom.us/j/123") == nil)
        #expect(link("https://meet.google.com@example.com/abc-defg-hij") == nil)
        #expect(link("https://example.com/?next=https://meet.google.com/abc-defg-hij") == nil)
    }

    @Test func unwrapsSafelinks() {
        let inner = "https%3A%2F%2Fteams.microsoft.com%2Fl%2Fmeetup-join%2Fabc%2F0"
        let wrapped = "https://eur01.safelinks.protection.outlook.com/?url=\(inner)&data=05%7C01&reserved=0"
        #expect(link(wrapped) == "https://teams.microsoft.com/l/meetup-join/abc/0")
    }

    @Test func safelinksWithUntrustedTargetIsIgnored() {
        let wrapped = "https://eur01.safelinks.protection.outlook.com/?url=https%3A%2F%2Fexample.com%2Fpage&data=1"
        #expect(link(wrapped) == nil)
    }

    @Test func safelinksNestingIsBounded() {
        var url = "https://meet.google.com/abc-defg-hij"
        for _ in 0..<5 {
            let encoded = url.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? url
            url = "https://eur01.safelinks.protection.outlook.com/?url=\(encoded)"
        }
        #expect(link(url) == nil)
    }

    @Test func firstTrustedLinkWinsAndSourcesAreOrdered() throws {
        let sources = MeetingLinkSources(
            url: URL(string: "https://example.com/agenda"),
            location: "Room 4, https://example.zoom.us/j/111",
            notes: "https://meet.google.com/abc-defg-hij"
        )
        #expect(MeetingLinkExtractor.firstLink(in: sources)?.absoluteString == "https://example.zoom.us/j/111")
        let urlFirst = MeetingLinkSources(
            url: URL(string: "https://meet.google.com/abc-defg-hij"), location: "https://example.zoom.us/j/111", notes: nil)
        #expect(MeetingLinkExtractor.firstLink(in: urlFirst)?.absoluteString == "https://meet.google.com/abc-defg-hij")
    }

    @Test func skipsUntrustedBeforeTrustedInSameText() {
        #expect(link("Docs https://example.com/a then https://example.zoom.us/j/5") == "https://example.zoom.us/j/5")
    }

    @Test func noLinkReturnsNil() {
        #expect(MeetingLinkExtractor.firstLink(in: MeetingLinkSources(url: nil, location: "Room 4", notes: nil)) == nil)
    }
}
