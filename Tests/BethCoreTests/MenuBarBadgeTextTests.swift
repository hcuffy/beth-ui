import Testing

@testable import BethCore

struct MenuBarBadgeTextTests {
    @Test func textIsHiddenAtZeroAndCappedAtNinetyNine() {
        #expect(MenuBarBadge.text(count: 0) == nil)
        #expect(MenuBarBadge.text(count: -3) == nil)
        #expect(MenuBarBadge.text(count: 7) == "7")
        #expect(MenuBarBadge.text(count: 99) == "99")
        #expect(MenuBarBadge.text(count: 100) == "99+")
    }

    @Test func accessibilityLabelNamesTheCount() {
        #expect(MenuBarBadge.accessibilityLabel(count: 0) == nil)
        #expect(MenuBarBadge.accessibilityLabel(count: 1) == "1 item needs you")
        #expect(MenuBarBadge.accessibilityLabel(count: 4) == "4 items need you")
    }
}
