import Foundation
import Testing

@testable import BethCore

struct VacationReplyTemplateTests {
    private func context(message: String? = nil, returnDay: VacationReturnDay? = nil, locale: String = "en_GB") -> VacationReplyContext {
        VacationReplyContext(message: message, returnDay: returnDay, timeZone: VacationFixtures.utc, locale: Locale(identifier: locale))
    }

    @Test func theDefaultReplyHasNoReturnDate() {
        #expect(VacationReplyTemplate.text(for: context()) == "I'm currently on vacation and away from Slack.")
    }

    @Test func aCustomMessageReplacesTheDefault() {
        #expect(VacationReplyTemplate.text(for: context(message: "Gone fishing.")) == "Gone fishing.")
    }

    @Test func anEmptyMessageFallsBackToTheDefault() {
        #expect(VacationReplyTemplate.text(for: context(message: "   ")) == VacationReplyTemplate.defaultMessage)
    }

    @Test func theReturnDateIsAddedAsASecondSentence() {
        let text = VacationReplyTemplate.text(for: context(returnDay: VacationFixtures.returnDay(10)))
        #expect(text == "I'm currently on vacation and away from Slack. I'll be back on Monday, 25 January 2027.")
    }

    @Test func theDateFollowsTheLocale() {
        let text = VacationReplyTemplate.text(for: context(returnDay: VacationFixtures.returnDay(10), locale: "en_US"))
        #expect(text.hasSuffix("I'll be back on Monday, January 25, 2027."))
    }

    @Test func aMessageWithoutAFinalStopGetsOneBeforeTheDate() {
        let text = VacationReplyTemplate.text(for: context(message: "Away", returnDay: VacationFixtures.returnDay(10)))
        #expect(text == "Away. I'll be back on Monday, 25 January 2027.")
        let excited = VacationReplyTemplate.text(for: context(message: "Away!", returnDay: VacationFixtures.returnDay(10)))
        #expect(excited == "Away! I'll be back on Monday, 25 January 2027.")
    }

    @Test func slackMarkupCharactersAreEscaped() {
        #expect(VacationReplyTemplate.text(for: context(message: "<!channel> R&D")) == "&lt;!channel&gt; R&amp;D")
    }

    @Test func newlinesAndControlCharactersBecomeOneLine() {
        #expect(VacationReplyTemplate.text(for: context(message: "Away\nuntil\tlater\u{0007}")) == "Away until later")
    }

    @Test func aLongMessageIsCut() {
        let text = VacationReplyTemplate.text(for: context(message: String(repeating: "a", count: 900)))
        #expect(text.count == VacationReplyTemplate.maximumLength)
    }
}
