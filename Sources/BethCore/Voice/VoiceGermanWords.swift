import Foundation

public enum VoiceGermanWords {
    private static let dropped: Set<String> = [
        "die", "der", "das", "den", "dem", "ein", "eine", "einen", "bitte", "mal", "mir", "meine", "meinen",
    ]

    private static let translations: [String: String] = [
        "offne": "open", "offnen": "open", "zeige": "show", "zeig": "show", "gehe": "go", "geh": "go",
        "zu": "to", "zum": "to", "zur": "to", "springe": "jump", "spring": "jump", "starte": "start",
        "stoppe": "stop", "stopp": "stop", "beende": "stop", "neues": "new", "neuer": "new", "neue": "new",
        "wartenden": "waiting", "wartende": "waiting", "wartet": "waiting", "agenten": "agents", "agent": "agent",
        "posteingang": "inbox", "aufgaben": "tasks", "aufgabe": "task", "projekte": "projects", "projekt": "project",
        "einstellungen": "settings", "zeit": "time", "zeiterfassung": "timer", "zeitmessung": "timer",
        "kalender": "calendar", "aktualisiere": "refresh", "lade": "refresh",
    ]

    public static func withoutArticles(_ words: [String]) -> [String] {
        words.filter { $0 == "ein" || !dropped.contains($0) }
    }

    public static func translate(_ words: [String]) -> [String] {
        let mapped = words.filter { !dropped.contains($0) }.map { translations[$0] ?? $0 }
        var result: [String] = []
        for word in mapped {
            if word == "agents", result.last == "waiting" {
                result.append("agent")
            } else {
                result.append(word)
            }
        }
        return result
    }
}
