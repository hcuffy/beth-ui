public struct VoiceHelpEntry: Equatable, Sendable {
    public let english: String
    public let german: String
}

public struct VoiceHelpGroup: Equatable, Identifiable, Sendable {
    public let risk: VoiceActionRisk
    public let title: String
    public let detail: String
    public let entries: [VoiceHelpEntry]

    public var id: String { title }
}

public enum VoiceHelpCatalog {
    public static let groups: [VoiceHelpGroup] = [
        group(.immediate, title: ("Immediate", "Runs at once."), phrases: immediate),
        group(.undoable, title: ("Undoable", "Runs at once. \"Undo\" takes it back."), phrases: undoable),
        group(.confirm, title: ("Confirm", "Asks first. Say \"confirm\" or \"cancel\"."), phrases: confirm),
        group(.screenOnly, title: ("Screen only", "Opens the screen. You finish by hand."), phrases: screenOnly),
    ]

    private static let immediate = [
        ("open inbox", "offne posteingang"), ("next", "nachster"), ("previous", "vorheriger"), ("open", "offnen"),
        ("item three", "eintrag drei"), ("select 3", "nummer 3"), ("scroll down", "nach unten scrollen"),
        ("scroll up", "nach oben scrollen"), ("scroll to top", "ganz nach oben"), ("scroll to bottom", "ganz nach unten"),
        ("type hello", "tippe hallo"), ("filter for release", "filtern nach release"), ("clear filter", "filter loschen"),
        ("open voice settings", "offne spracheinstellungen"), ("what can i say", "was kann ich sagen"), ("cancel", "abbrechen"),
        ("show beth", "zeige beth"), ("stop listening", "sprachsteuerung beenden"),
    ]

    private static let undoable = [
        ("done", "erledigt"), ("snooze", "schlummern"), ("snooze until tomorrow", "bis morgen schlummern"),
        ("add task call Ann", "neue aufgabe Ann anrufen"), ("show terminal", "terminal einblenden"),
        ("hide terminal", "terminal ausblenden"),
    ]

    private static let confirm = [
        ("turn focus on", "fokus einschalten"), ("turn vacation on", "urlaubsmodus einschalten"),
        ("start timer for review", "starte timer fur review"), ("stop timer", "timer stoppen"),
    ]

    private static let screenOnly = [
        ("approve repository", "approve repository"), ("add token", "add token"), ("uninstall", "uninstall"),
        ("git reset", "git reset"), ("drop stash", "drop stash"),
    ]

    private static func group(_ risk: VoiceActionRisk, title: (String, String), phrases: [(String, String)]) -> VoiceHelpGroup {
        VoiceHelpGroup(risk: risk, title: title.0, detail: title.1, entries: phrases.map { VoiceHelpEntry(english: $0.0, german: $0.1) })
    }
}
