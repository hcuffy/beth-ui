import Foundation

enum VoiceGrammarPhrases {
    static let english: [String: VoiceAction] = build(
        controls + scrolling + terminal + focus + vacation + screens + triage + filterAndTimer, sections: sectionPhrases + settingsPhrases)

    static let german: [String: VoiceAction] = build(germanPhrases + germanTriage + germanScrolling, sections: [])

    static let controlActions: [VoiceAction] = [.confirm, .cancel, .undo, .stopListening]

    private static var controls: [(VoiceAction, [String])] {
        [
            (.confirm, ["confirm"]), (.cancel, ["cancel"]), (.undo, ["undo"]), (.stopListening, ["stop listening", "exit voice control"]),
            (.showBeth, ["show beth"]), (.showHelp, ["what can i say"]),
        ]
    }

    private static var scrolling: [(VoiceAction, [String])] {
        [
            (.scroll(.up), ["scroll up"]), (.scroll(.down), ["scroll down"]), (.scroll(.top), ["scroll to top"]),
            (.scroll(.bottom), ["scroll to bottom"]),
        ]
    }

    private static var germanScrolling: [(VoiceAction, [String])] {
        [
            (.scroll(.up), ["nach oben scrollen", "scrolle nach oben", "hoch scrollen"]),
            (.scroll(.down), ["nach unten scrollen", "scrolle nach unten", "runter scrollen"]),
            (.scroll(.top), ["ganz nach oben", "zum anfang scrollen"]),
            (.scroll(.bottom), ["ganz nach unten", "zum ende scrollen"]),
            (.showHelp, ["was kann ich sagen"]),
        ]
    }

    private static var terminal: [(VoiceAction, [String])] {
        [
            (.setTerminal(isVisible: true), ["show terminal", "open terminal"]),
            (.setTerminal(isVisible: false), ["hide terminal"]),
        ]
    }

    private static var focus: [(VoiceAction, [String])] {
        [(.setFocus(true), ["turn focus on", "turn on focus"]), (.setFocus(false), ["turn focus off", "turn off focus"])]
    }

    private static var vacation: [(VoiceAction, [String])] {
        [
            (.setVacation(true), ["turn vacation on", "turn on vacation", "turn vacation mode on", "turn on vacation mode"]),
            (.setVacation(false), ["turn vacation off", "turn off vacation", "turn vacation mode off", "turn off vacation mode"]),
        ]
    }

    private static var screens: [(VoiceAction, [String])] {
        [
            (.screenTask(.approveRepository), ["approve repository"]),
            (.screenTask(.manageTokens), ["add token", "delete token", "remove token"]),
            (.screenTask(.uninstall), ["uninstall", "uninstall beth"]),
            (.screenTask(.deleteInsightsData), ["delete insights data"]),
            (.screenTask(.resetGit), ["git reset", "reset repository"]),
            (.screenTask(.dropStash), ["drop stash", "git drop"]),
        ]
    }

    private static var triage: [(VoiceAction, [String])] {
        [
            (.inbox(.next), ["next"]), (.inbox(.previous), ["previous"]), (.inbox(.first), ["first"]), (.inbox(.open), ["open"]),
            (.inbox(.done), ["done"]), (.inbox(.snoozeOneHour), ["snooze"]), (.inbox(.snoozeTomorrow), ["snooze until tomorrow"]),
        ]
    }

    private static var filterAndTimer: [(VoiceAction, [String])] {
        [(.clearFilter, ["clear filter", "clear filters"]), (.stopTimer, ["stop timer"])]
    }

    private static var germanTriage: [(VoiceAction, [String])] {
        [
            (.inbox(.next), ["nachster", "nachste", "nachstes", "weiter"]),
            (.inbox(.previous), ["vorheriger", "vorherige", "vorheriges", "zuruck"]),
            (.inbox(.first), ["erster", "erste", "erstes"]),
            (.inbox(.open), ["offnen"]),
            (.inbox(.done), ["erledigt"]),
            (.inbox(.snoozeOneHour), ["schlummern", "zuruckstellen"]),
            (.inbox(.snoozeTomorrow), ["bis morgen schlummern", "bis morgen zuruckstellen", "schlummern bis morgen"]),
            (.clearFilter, ["filter loschen", "filter entfernen", "filter zurucksetzen"]),
            (.stopTimer, ["stoppe timer", "timer stoppen", "beende timer", "zeiterfassung stoppen"]),
        ]
    }

    private static var sectionPhrases: [(VoiceAction, [String])] {
        VoiceSection.allCases.map { section in
            (.navigate(section), verbs(section.rawValue))
        }
    }

    private static var settingsPhrases: [(VoiceAction, [String])] {
        VoiceSettingsTab.allCases.map { tab in
            let name = tab == .remoteConnector ? "remote connector" : tab.rawValue
            return (.openSettings(tab), verbs("\(name) settings") + ["\(name) settings"])
        }
    }

    private static var germanPhrases: [(VoiceAction, [String])] {
        [
            (.confirm, ["bestatigen"]), (.cancel, ["abbrechen"]), (.undo, ["ruckgangig"]),
            (.stopListening, ["hor auf zuzuhoren", "sprachsteuerung beenden"]), (.showBeth, ["zeige beth", "zeig beth"]),
            (.setTerminal(isVisible: true), ["terminal einblenden"]),
            (.setTerminal(isVisible: false), ["terminal ausblenden", "verstecke terminal"]),
            (.setFocus(true), ["fokus einschalten", "schalte fokus ein"]),
            (.setFocus(false), ["fokus ausschalten", "schalte fokus aus"]),
            (.setVacation(true), ["urlaubsmodus einschalten", "schalte urlaubsmodus ein"]),
            (.setVacation(false), ["urlaubsmodus ausschalten", "schalte urlaubsmodus aus"]),
            (.openSettings(.voice), ["offne spracheinstellungen", "zeige spracheinstellungen"]),
        ]
    }

    private static func verbs(_ name: String) -> [String] {
        ["open \(name)", "show \(name)", "go to \(name)"]
    }

    private static func build(_ fixed: [(VoiceAction, [String])], sections: [(VoiceAction, [String])]) -> [String: VoiceAction] {
        let pairs = (fixed + sections).flatMap { action, phrases in phrases.map { ($0, action) } }
        return Dictionary(pairs, uniquingKeysWith: { first, _ in first })
    }
}
