import Testing

@testable import BethCore

struct VoiceGrammarPaletteTests {
    private static let jumpWaiting = PaletteItem(id: "action:jump-waiting", title: "Jump to waiting agent", group: .action)
    private static let startTask = PaletteItem(id: "task-start:github:issue:example/app:ABC-327", title: "Start ABC-327 Fix login", group: .task)
    private static let closeTab = PaletteItem(id: "action:close-tab", title: "Close terminal tab", group: .action)
    private static let claude = PaletteItem(id: "project-claude:/Users/example/app", title: "Claude in app", group: .project)
    private static let focus = PaletteItem(id: "action:toggle-focus", title: "Toggle Focus auto-reply", group: .action)
        .adding(keywords: ["focus", "slack", "reply", "away"])
    private static let unknown = PaletteItem(id: "action:brand-new", title: "Brand new thing", group: .action)

    private static let items = [jumpWaiting, startTask, closeTab, claude, focus, unknown]

    private func parse(_ transcript: String, items: [PaletteItem] = items) -> VoiceGrammarResult {
        VoiceGrammar.parse(transcript, items: items)
    }

    @Test func sectionPhrasesNavigate() {
        #expect(parse("Open the inbox.") == .action(.navigate(.inbox)))
        #expect(parse("Hey Beth, please show agents") == .action(.navigate(.agents)))
        #expect(parse("go to\u{0007} tasks") == .action(.navigate(.tasks)))
    }

    @Test(arguments: VoiceSection.allCases)
    func everySectionHasAPhrase(section: VoiceSection) {
        #expect(parse("open \(section.rawValue)") == .action(.navigate(section)))
    }

    @Test(arguments: VoiceSettingsTab.allCases)
    func everySettingsTabHasAPhrase(tab: VoiceSettingsTab) {
        let name = tab == .remoteConnector ? "remote connector" : tab.rawValue
        #expect(parse("open \(name) settings") == .action(.openSettings(tab)))
    }

    @Test func terminalFocusAndVacationPhrases() {
        #expect(parse("show terminal") == .action(.setTerminal(isVisible: true)))
        #expect(parse("hide the terminal") == .action(.setTerminal(isVisible: false)))
        #expect(parse("turn focus on") == .action(.setFocus(true)))
        #expect(parse("turn focus off") == .action(.setFocus(false)))
        #expect(parse("turn vacation on") == .action(.setVacation(true)))
        #expect(parse("turn vacation off") == .action(.setVacation(false)))
    }

    @Test(arguments: ["focus", "toggle focus", "vacation", "focus on please now", "turn focus on confirm", "open", "why is main failing?"])
    func looseSpeechDoesNothing(transcript: String) {
        #expect(parse(transcript) == .noMatch)
    }

    @Test func paletteNeedsTheExactTitle() {
        #expect(parse("jump to the waiting agent") == .paletteItem(Self.jumpWaiting))
        #expect(parse("start ABC 327 fix login") == .paletteItem(Self.startTask))
        #expect(parse("start ABC 327") == .noMatch)
        #expect(parse("toggle focus auto reply") == .paletteItem(Self.focus))
    }

    @Test func itemsWithoutATierNeverMatch() {
        #expect(parse("brand new thing") == .noMatch)
    }

    @Test func twoItemsWithOneTitleMatchNothing() {
        let other = PaletteItem(id: "task-start:github:issue:example/other:ABC-327", title: Self.startTask.title, group: .task)
        #expect(parse("start abc 327 fix login", items: Self.items + [other]) == .noMatch)
    }

    @Test func controlWordsComeFirst() {
        let item = PaletteItem(id: "plugin:confirm", title: "Confirm", group: .plugin)
        #expect(parse("confirm", items: [item]) == .action(.confirm))
        #expect(VoiceGrammar.control("Beth, cancel") == .cancel)
        #expect(VoiceGrammar.control("undo") == .undo)
        #expect(VoiceGrammar.control("stop listening") == .stopListening)
        #expect(VoiceGrammar.control("open inbox") == nil)
    }
}
