import Testing

@testable import BethCore

struct VoiceCommandMatcherTests {
    private static let inbox = PaletteItem(id: "go:inbox", title: "Go to Inbox", group: .navigation)
    private static let agents = PaletteItem(id: "go:agents", title: "Go to Agents", group: .navigation)
    private static let jumpWaiting = PaletteItem(id: "action:jump-waiting", title: "Jump to waiting agent", group: .action)
    private static let startTask = PaletteItem(id: "task-start:github:issue:example/app:ABC-327", title: "Start ABC-327 Fix login", group: .task)
    private static let openTask = PaletteItem(id: "task-open:github:issue:example/app:ABC-327", title: "Open ABC-327 Fix login", group: .task)
    private static let closeTab = PaletteItem(id: "action:close-tab", title: "Close terminal tab", group: .action)
    private static let claude = PaletteItem(id: "project-claude:/Users/example/app", title: "Claude in app", group: .project)

    private static let items = [inbox, agents, jumpWaiting, startTask, openTask, closeTab, claude]

    private func decide(_ transcript: String, items: [PaletteItem] = items) -> VoiceCommandDecision {
        VoiceCommandMatcher.decide(transcript, items: items)
    }

    @Test func openInboxRunsGoToInbox() {
        #expect(decide("Open the inbox.") == .run(Self.inbox))
    }

    @Test func heyBethPleaseIsIgnored() {
        #expect(decide("Hey Beth, please show agents") == .run(Self.agents))
    }

    @Test func jumpToTheWaitingAgentRuns() {
        #expect(decide("jump to the waiting agent") == .run(Self.jumpWaiting))
    }

    @Test func spokenIdentifierMatchesHyphenated() {
        #expect(decide("start ABC 327") == .run(Self.startTask))
    }

    @Test func closeTabGoesToThePaletteSelected() {
        #expect(decide("close terminal tab") == .palette(query: "close terminal tab", selectedId: "action:close-tab"))
    }

    @Test func claudeInProjectGoesToThePalette() {
        #expect(decide("claude in app") == .palette(query: "claude in app", selectedId: "project-claude:/Users/example/app"))
    }

    @Test func tieOpensThePalette() {
        let other = PaletteItem(id: "task-start:github:issue:example/app:ABC-31", title: "Start ABC-31 Other", group: .task)
        #expect(decide("start abc 3", items: Self.items + [other]) == .palette(query: "start abc 3", selectedId: nil))
    }

    @Test func freeSpeechKeepsTheWords() {
        #expect(decide("Why is the build failing on main?") == .palette(query: "Why is the build failing on main?", selectedId: nil))
    }

    @Test func fillersOnlyOpenThePalette() {
        #expect(decide("please the") == .palette(query: "please the", selectedId: nil))
    }

    @Test func openUnknownSectionRunsNothing() {
        #expect(decide("open slack") == .palette(query: "open slack", selectedId: nil))
    }

    @Test func controlCharactersAreRemoved() {
        #expect(decide("go to\u{0007} inbox") == .run(Self.inbox))
    }

    @Test func askNeverRunsDirectly() {
        #expect(!VoiceCommandMatcher.runsDirectly(PaletteItem(id: "ask", title: "Ask Claude: x", group: .ask)))
        #expect(!VoiceCommandMatcher.runsDirectly(Self.closeTab))
        #expect(VoiceCommandMatcher.runsDirectly(Self.inbox))
    }
}
