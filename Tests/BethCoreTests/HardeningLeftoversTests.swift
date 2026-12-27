import CoreGraphics
import Foundation
import Testing

@testable import BethCore

struct HardeningLeftoversPolicyTests {
    @Test func approvalRequestsIgnoreQuietHoursAndSilence() {
        let blocked = NotificationDeliveryState(isQuiet: true, isSilenced: true)
        #expect(NotificationDeliveryPolicy.delivers(category: NotificationDeliveryPolicy.approvalCategory, state: blocked))
        #expect(!NotificationDeliveryPolicy.delivers(category: "slack", state: NotificationDeliveryState(isQuiet: true, isSilenced: false)))
        #expect(!NotificationDeliveryPolicy.delivers(category: "slack", state: NotificationDeliveryState(isQuiet: false, isSilenced: true)))
        #expect(NotificationDeliveryPolicy.delivers(category: "slack", state: NotificationDeliveryState(isQuiet: false, isSilenced: false)))
    }

    @Test(arguments: [
        VoiceAction.setFocus(true), .setVacation(false), .startTimer(note: "x"), .stopTimer, .addTask(title: "x"), .confirm, .cancel, .undo,
        .stopListening,
    ])
    func backgroundVoiceActionsKeepBethBehind(action: VoiceAction) {
        #expect(!VoiceWindowPolicy.needsWindow(for: action))
    }

    @Test(arguments: [
        VoiceAction.navigate(.inbox), .openSettings(.general), .setTerminal(isVisible: true), .showBeth, .showHelp, .typeText("x"),
        .setFilter("x"), .selectRow(1),
    ])
    func onScreenVoiceActionsShowBeth(action: VoiceAction) {
        #expect(VoiceWindowPolicy.needsWindow(for: action))
    }

    @Test func paletteItemsShowBethOnlyWhenTheyHaveSomethingToShow() {
        for id in ["action:mute", "action:refresh-tasks", "action:toggle-focus", "mcp-widget:1"] {
            #expect(!VoiceWindowPolicy.needsWindow(forItemId: id), "\(id)")
        }
        for id in ["go:inbox", "timer:start", "timer:stop", "action:new-tab", "project-claude:/work", "mcp-connect:1"] {
            #expect(VoiceWindowPolicy.needsWindow(forItemId: id), "\(id)")
        }
        #expect(!VoiceWindowPolicy.needsWindow(forItemId: "ask"))
        #expect(!VoiceWindowPolicy.needsWindow(forItemId: "unknown:1"))
    }

    @Test func voiceTiersAgreeForWidgetRefreshAndTimer() {
        #expect(PaletteVoicePolicy.risk(forItemId: "mcp-widget:1") == .confirm)
        #expect(VoiceAction.startTimer(note: "x").risk == .confirm)
        #expect(VoiceAction.stopTimer.risk == .confirm)
        for item in TimerPaletteEntries.items() {
            #expect(PaletteVoicePolicy.risk(forItemId: item.id) == .immediate)
            #expect(TimerPaletteEntries.request(forItemId: item.id) != nil)
        }
    }

    @Test func windowMinimumShrinksToSmallScreens() {
        #expect(ScreenFit.windowMinimum(visible: nil) == CGSize(width: 980, height: 600))
        #expect(ScreenFit.windowMinimum(visible: CGSize(width: 2000, height: 1200)) == CGSize(width: 980, height: 600))
        #expect(ScreenFit.windowMinimum(visible: CGSize(width: 900, height: 550)) == CGSize(width: 900, height: 498))
    }

    @Test func windowMinimumIsNeverNegative() {
        #expect(ScreenFit.windowMinimum(visible: .zero) == CGSize(width: 0, height: 0))
    }

    @Test func menuPanelScrollsOnlyWhatDoesNotFit() {
        #expect(ScreenFit.panelScrollHeight(content: 300, footer: 150, visible: 800) == 300)
        #expect(ScreenFit.panelScrollHeight(content: 900, footer: 150, visible: 800) == 602)
        #expect(ScreenFit.panelScrollHeight(content: 900, footer: 700, visible: 800) == 120)
        #expect(ScreenFit.panelScrollHeight(content: 900, footer: 150, visible: nil) == 900)
    }
}
