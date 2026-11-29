import Testing

@testable import BethCore

struct SlackMarkupTests {
    @Test func knownUserMentionsBecomeNames() {
        #expect(SlackMarkup.plainText("hi <@U000A>!", names: ["U000A": "Ann"]) == "hi @Ann!")
    }

    @Test func unknownMentionsUseTheLabelOrAGenericWord() {
        #expect(SlackMarkup.plainText("<@U000A|ann> and <@U000B>") == "@ann and @someone")
    }

    @Test func linksBecomeTheirLabelOrTheirTarget() {
        #expect(SlackMarkup.plainText("see <https://example.com/a|the page>") == "see the page")
        #expect(SlackMarkup.plainText("see <https://example.com/a>") == "see https://example.com/a")
        #expect(SlackMarkup.plainText("write <mailto:a@example.com|Ann>") == "write Ann")
    }

    @Test func channelsAndBroadcastsAreReadable() {
        #expect(SlackMarkup.plainText("<#C000|general> <!here> <!channel> <!subteam^S000|@team>") == "#general @here @channel @team")
    }

    @Test func entitiesAreDecodedOnceAndAfterMarkup() {
        #expect(SlackMarkup.plainText("a &amp; b &lt;c&gt; &amp;lt;") == "a & b <c> &lt;")
    }

    @Test func escapedAngleBracketsAreNotTreatedAsMarkup() {
        #expect(SlackMarkup.plainText("&lt;@U000A&gt;") == "<@U000A>")
    }

    @Test func controlCharactersAreStrippedAndTextIsCapped() {
        #expect(SlackMarkup.plainText("a\u{0007}b\u{001B}[31mc") == "ab[31mc")
        let long = String(repeating: "x", count: 500)
        #expect(SlackMarkup.plainText(long).count == SlackMarkup.textLimit)
    }

    @Test func unterminatedMarkupStaysAsText() {
        #expect(SlackMarkup.plainText("a < b") == "a < b")
    }

    @Test func mentionedUserIdsAreFoundOnceInOrder() {
        #expect(SlackMarkup.mentionedUserIds(in: "<@U000A> <#C000|x> <@U000B|bo> <@U000A>") == ["U000A", "U000B"])
    }

    @Test func markupIsNeverTurnedIntoMarkdownOrHtml() {
        #expect(SlackMarkup.plainText("&lt;b&gt;x&lt;/b&gt; *bold* `code`") == "<b>x</b> *bold* `code`")
    }
}
