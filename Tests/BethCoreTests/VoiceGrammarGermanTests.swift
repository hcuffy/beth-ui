import Testing

@testable import BethCore

struct VoiceGrammarGermanTests {
    private static let jumpWaiting = PaletteItem(id: "action:jump-waiting", title: "Jump to waiting agent", group: .action)
    private static let startTimer = TimerPaletteEntries.items()[0]
    private static let stopTimer = TimerPaletteEntries.items()[1]
    private static let items = [jumpWaiting, startTimer, stopTimer]

    private func parse(_ text: String, language: SpeechLanguage = .german) -> VoiceGrammarResult {
        VoiceGrammar.parse(text, items: Self.items, language: language)
    }

    @Test func germanNavigation() {
        #expect(parse("Gehe zum Posteingang") == .action(.navigate(.inbox)))
        #expect(parse("Öffne die Einstellungen") == .action(.navigate(.settings)))
        #expect(parse("Zeige das Terminal") == .action(.setTerminal(isVisible: true)))
    }

    @Test func germanSwitches() {
        #expect(parse("Schalte den Fokus ein") == .action(.setFocus(true)))
        #expect(parse("Fokus ausschalten") == .action(.setFocus(false)))
        #expect(parse("Urlaubsmodus einschalten") == .action(.setVacation(true)))
        #expect(parse("Fokus") == .noMatch)
    }

    @Test func germanControlWords() {
        #expect(VoiceGrammar.control("Bestätigen", language: .german) == .confirm)
        #expect(VoiceGrammar.control("Abbrechen", language: .german) == .cancel)
        #expect(VoiceGrammar.control("Rückgängig", language: .german) == .undo)
    }

    @Test func germanPaletteWords() {
        #expect(parse("Springe zum wartenden Agenten") == .paletteItem(Self.jumpWaiting))
        #expect(parse("Starte Timer") == .paletteItem(Self.startTimer))
        #expect(parse("Stoppe den Timer") == .paletteItem(Self.stopTimer))
        #expect(parse("start timer") == .paletteItem(Self.startTimer))
    }

    @Test func germanWordsAreIgnoredForEnglishSpeech() {
        #expect(parse("Gehe zum Posteingang", language: .english) == .noMatch)
        #expect(parse("Fokus einschalten", language: .english) == .noMatch)
    }

    @Test func timerItemIdsMapToRequests() {
        #expect(TimerPaletteEntries.request(forItemId: "timer:start") == .start)
        #expect(TimerPaletteEntries.request(forItemId: "timer:stop") == .stop)
        #expect(TimerPaletteEntries.request(forItemId: "action:voice") == nil)
    }
}
