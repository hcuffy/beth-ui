import Foundation

public enum HelperMatching {
    public static func session(named name: String, in snapshots: [SessionSnapshot]) -> SessionSnapshot? {
        let needle = fold(name)
        guard !needle.isEmpty else { return nil }
        return snapshots.first { $0.isLive && (fold($0.title).contains(needle) || fold($0.projectName).contains(needle)) }
    }

    public static func repository(named name: String, in repositories: [GitRepository]) -> GitRepository? {
        let needle = fold(name)
        guard !needle.isEmpty else { return nil }
        return repositories.first { fold($0.name) == needle } ?? repositories.first { fold($0.name).hasPrefix(needle) }
    }

    public static func task(identifier: String, in items: [WorkItem]) -> WorkItem? {
        let needle = fold(identifier)
        guard !needle.isEmpty else { return nil }
        let matches = items.filter { fold($0.identifier) == needle }
        return matches.first { $0.kind == .issue } ?? matches.first
    }

    private static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).trimmingCharacters(in: .whitespaces)
    }
}
