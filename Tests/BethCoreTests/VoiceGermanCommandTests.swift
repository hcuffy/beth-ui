import Testing

@testable import BethCore

struct VoiceGermanCommandTests {
    private static let inbox = PaletteItem(id: "go:inbox", title: "Go to Inbox", group: .navigation)
    private static let settings = PaletteItem(id: "go:settings", title: "Go to Settings", group: .navigation)
    private static let jumpWaiting = PaletteItem(id: "action:jump-waiting", title: "Jump to waiting agent", group: .action)
    private static let startTimer = TimerPaletteEntries.items()[0]
    private static let stopTimer = TimerPaletteEntries.items()[1]
    private static let items = [inbox, settings, jumpWaiting, startTimer, stopTimer]

    private func decide(_ text: String, language: SpeechLanguage = .german) -> VoiceCommandDecision {
        VoiceCommandMatcher.decide(text, items: Self.items, language: language)
    }

    @Test func gehZumPosteingangRuns() {
        #expect(decide("Gehe zum Posteingang") == .run(Self.inbox))
    }

    @Test func offneDieEinstellungenRuns() {
        #expect(decide("Öffne die Einstellungen") == .run(Self.settings))
    }

    @Test func springeZumWartendenAgentenRuns() {
        #expect(decide("Springe zum wartenden Agenten") == .run(Self.jumpWaiting))
    }

    @Test func starteTimerRuns() {
        #expect(decide("Starte Timer") == .run(Self.startTimer))
    }

    @Test func stoppeTimerRuns() {
        #expect(decide("Stoppe den Timer") == .run(Self.stopTimer))
    }

    @Test func germanWordsAreIgnoredForEnglishSpeech() {
        #expect(decide("Gehe zum Posteingang", language: .english) == .palette(query: "Gehe zum Posteingang", selectedId: nil))
    }

    @Test func englishTimerCommandsRun() {
        #expect(decide("start timer", language: .english) == .run(Self.startTimer))
        #expect(decide("stop the timer", language: .english) == .run(Self.stopTimer))
    }

    @Test func timerItemIdsMapToRequests() {
        #expect(TimerPaletteEntries.request(forItemId: "timer:start") == .start)
        #expect(TimerPaletteEntries.request(forItemId: "timer:stop") == .stop)
        #expect(TimerPaletteEntries.request(forItemId: "action:voice") == nil)
    }

    @Test func unrelatedGermanSpeechOpensThePalette() {
        #expect(decide("Mach das Fenster zu") == .palette(query: "Mach das Fenster zu", selectedId: nil))
        #expect(decide("zu") == .palette(query: "zu", selectedId: nil))
    }

    @Test func englishTimerCommandStillWorksInGermanMode() {
        #expect(decide("start timer") == .run(Self.startTimer))
    }
}
