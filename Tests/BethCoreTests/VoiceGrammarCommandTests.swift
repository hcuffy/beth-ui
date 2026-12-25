import Testing

@testable import BethCore

struct VoiceGrammarCommandTests {
    @Test(arguments: [
        ("next", VoiceAction.inbox(.next)), ("Previous.", .inbox(.previous)), ("first", .inbox(.first)), ("open", .inbox(.open)),
        ("done", .inbox(.done)), ("snooze", .inbox(.snoozeOneHour)), ("snooze until tomorrow", .inbox(.snoozeTomorrow)),
        ("clear the filter", .clearFilter), ("stop the timer", .stopTimer),
        ("Filter release notes.", .setFilter("release notes")), ("Add a task, Buy the milk.", .addTask(title: "Buy the milk")),
        ("Hey Beth, add task call Ann", .addTask(title: "call Ann")), ("start timer for Code review", .startTimer(note: "Code review")),
    ])
    func english(phrase: String, action: VoiceAction) {
        #expect(VoiceGrammar.parse(phrase, items: []) == .action(action))
    }

    @Test(arguments: [
        ("nächster", VoiceAction.inbox(.next)), ("vorheriger", .inbox(.previous)), ("erster", .inbox(.first)), ("öffnen", .inbox(.open)),
        ("erledigt", .inbox(.done)), ("schlummern", .inbox(.snoozeOneHour)), ("bis morgen zurückstellen", .inbox(.snoozeTomorrow)),
        ("Filter löschen", .clearFilter), ("stoppe den Timer", .stopTimer), ("filtern nach Fehler", .setFilter("Fehler")),
        ("neue Aufgabe Milch kaufen", .addTask(title: "Milch kaufen")), ("starte den Timer Code Review", .startTimer(note: "Code Review")),
    ])
    func german(phrase: String, action: VoiceAction) {
        #expect(VoiceGrammar.parse(phrase, items: [], language: .german) == .action(action))
    }

    @Test(arguments: ["filter", "add task", "start timer", "please add", "the filter is broken"])
    func incompleteOrOtherSentencesDoNothing(phrase: String) {
        #expect(VoiceGrammar.parse(phrase, items: []) == .noMatch)
    }

    @Test func triageAndFilterNeedTheirScreen() {
        var state = VoiceLiveState()
        state.section = .agents
        #expect(VoiceActionPlanner.plan(for: .inbox(.done), state: state) == .refuse("Open the Inbox first."))
        #expect(VoiceActionPlanner.plan(for: .setFilter("x"), state: state) == .refuse("This screen has no filter."))
        state.section = .inbox
        #expect(VoiceActionPlanner.plan(for: .inbox(.done), state: state) == .perform)
        #expect(VoiceActionPlanner.plan(for: .setFilter("x"), state: state) == .perform)
    }
}
