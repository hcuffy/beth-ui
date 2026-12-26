import Testing

@testable import BethCore

struct VoiceReachGrammarTests {
    private func parse(_ text: String, _ language: SpeechLanguage = .english) -> VoiceGrammarResult {
        VoiceGrammar.parse(text, items: [], language: language)
    }

    @Test(arguments: [
        ("scroll up", VoiceScroll.up), ("Scroll down.", .down), ("scroll to top", .top), ("scroll to the bottom", .bottom),
    ])
    func englishScrolling(_ text: String, _ scroll: VoiceScroll) {
        #expect(parse(text) == .action(.scroll(scroll)))
    }

    @Test(arguments: [
        ("nach oben scrollen", VoiceScroll.up), ("Scrolle nach unten.", .down), ("ganz nach oben", .top), ("ganz nach unten", .bottom),
    ])
    func germanScrolling(_ text: String, _ scroll: VoiceScroll) {
        #expect(parse(text, .german) == .action(.scroll(scroll)))
    }

    @Test func helpPhraseInBothLanguages() {
        #expect(parse("What can I say?") == .action(.showHelp))
        #expect(parse("Was kann ich sagen?", .german) == .action(.showHelp))
    }

    @Test(arguments: [("item three", 3), ("select 3", 3), ("Select item twelve.", 12), ("number 21", 21), ("row one", 1)])
    func englishRows(_ text: String, _ number: Int) {
        #expect(parse(text) == .action(.selectRow(number)))
    }

    @Test(arguments: [("Eintrag drei", 3), ("Nummer 7", 7), ("wähle zwölf", 12), ("Zeile eins", 1)])
    func germanRows(_ text: String, _ number: Int) {
        #expect(parse(text, .german) == .action(.selectRow(number)))
    }

    @Test(arguments: ["item zero", "item 0", "select all", "number", "item three four"])
    func nonNumbersAreNotRows(_ text: String) {
        #expect(parse(text) == .noMatch)
    }

    @Test func typeKeepsTheDictatedText() {
        #expect(parse("Type Hello World.") == .action(.typeText("Hello World")))
        #expect(parse("Tippe Grüße an alle", .german) == .action(.typeText("Grüße an alle")))
        #expect(parse("type") == .noMatch)
    }

    @Test func typedTextNeverCarriesAReturn() {
        #expect(parse("type ls\nrm") == .action(.typeText("ls rm")))
    }

    @Test func newActionsAreImmediate() {
        for action in [VoiceAction.scroll(.up), .selectRow(1), .typeText("a"), .showHelp] {
            #expect(action.risk == .immediate)
        }
    }

    @Test func rowSelectionNeedsANumberedScreen() {
        var state = VoiceLiveState()
        for section in VoiceSection.allCases {
            state.section = section
            let isAllowed = VoiceActionPlanner.plan(for: .selectRow(1), state: state) == .perform
            #expect(isAllowed == (section == .inbox || section == .tasks))
        }
    }

    @Test(arguments: VoiceHelpCatalog.groups)
    func everyHelpPhraseParsesToItsTier(_ group: VoiceHelpGroup) {
        for entry in group.entries {
            for (text, language) in [(entry.english, SpeechLanguage.english), (entry.german, .german)] {
                guard case .action(let action) = parse(text, language) else {
                    Issue.record("\(text) does not parse")
                    continue
                }
                #expect(action.risk == group.risk, "\(text)")
            }
        }
    }

    @Test func helpListsEveryTier() {
        #expect(VoiceHelpCatalog.groups.map(\.risk) == [.immediate, .undoable, .confirm, .screenOnly])
    }
}
