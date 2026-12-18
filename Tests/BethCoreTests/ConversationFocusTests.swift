import BethCore
import Testing

struct ConversationFocusTests {
    @Test func startsCollapsedWithNothingToScrollTo() {
        let focus = ConversationFocus()
        #expect(!focus.isExpanded)
        #expect(focus.target(messageCount: 10) == nil)
    }

    @Test func openingAMatchAfterTheViewAppearedExpandsAndTargetsIt() {
        var focus = ConversationFocus()
        focus.open(messageIndex: nil)
        #expect(!focus.isExpanded)
        focus.open(messageIndex: 4)
        #expect(focus.isExpanded)
        #expect(focus.target(messageCount: 10) == 4)
    }

    @Test func aSecondMatchInTheSameSessionMovesTheTarget() {
        var focus = ConversationFocus()
        focus.open(messageIndex: 4)
        focus.didScroll()
        #expect(focus.target(messageCount: 10) == nil)
        focus.open(messageIndex: 4)
        #expect(focus.target(messageCount: 10) == 4)
        focus.open(messageIndex: 7)
        #expect(focus.target(messageCount: 10) == 7)
    }

    @Test func targetBeyondTheLoadedMessagesIsIgnored() {
        var focus = ConversationFocus()
        focus.open(messageIndex: 12)
        #expect(focus.target(messageCount: 10) == nil)
    }

    @Test func collapsedViewDoesNotScroll() {
        var focus = ConversationFocus()
        focus.open(messageIndex: 2)
        focus.isExpanded = false
        #expect(focus.target(messageCount: 10) == nil)
    }
}
