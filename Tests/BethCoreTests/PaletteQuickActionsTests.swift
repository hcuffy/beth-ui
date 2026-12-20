import Testing

@testable import BethCore

struct PaletteQuickActionsTests {
    private func kinds(_ state: PaletteQuickActionState) -> [PaletteQuickAction.Kind] {
        PaletteQuickActions.actions(for: state).map(\.kind)
    }

    @Test func everythingOffOffersOnlyMute() {
        let state = PaletteQuickActionState(hasSlack: false, isFocusActive: false, isMuted: false, isInsightsEnabled: false)
        #expect(kinds(state) == [.mute])
    }

    @Test func slackOffersFocusAndInsightsOffersScan() {
        let state = PaletteQuickActionState(hasSlack: true, isFocusActive: false, isMuted: false, isInsightsEnabled: true)
        #expect(kinds(state) == [.toggleFocus, .mute, .scanInsights])
    }

    @Test func aRunningFocusStaysTogglableWithoutSlack() {
        let state = PaletteQuickActionState(hasSlack: false, isFocusActive: true, isMuted: false, isInsightsEnabled: false)
        #expect(kinds(state).contains(.toggleFocus))
    }

    @Test func mutedStateOffersUnmute() {
        let state = PaletteQuickActionState(hasSlack: false, isFocusActive: false, isMuted: true, isInsightsEnabled: false)
        #expect(kinds(state) == [.unmute])
    }

    @Test func idsAreUnique() {
        let state = PaletteQuickActionState(hasSlack: true, isFocusActive: true, isMuted: false, isInsightsEnabled: true)
        let ids = PaletteQuickActions.actions(for: state).map(\.id)
        #expect(Set(ids).count == ids.count)
    }
}
