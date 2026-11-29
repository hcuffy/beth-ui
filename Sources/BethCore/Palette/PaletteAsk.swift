import Foundation

public enum PaletteAsk {
    public static let itemId = "ask"
    public static let minimumCharacters = 3

    public static func prompt(for query: String) -> String {
        ControlCharacterSanitizer.singleLine(query)
    }

    public static func item(for query: String) -> PaletteItem? {
        let prompt = prompt(for: query)
        guard prompt.filter({ !$0.isWhitespace }).count >= minimumCharacters else { return nil }
        return PaletteItem(id: itemId, title: "Ask Claude: \(prompt)", group: .ask)
    }
}

public struct AskDirectoryCandidates: Equatable, Sendable {
    public var selectedTabDirectory: String?
    public var selectedProjectPath: String?
    public var projectsFolder: String?
    public var homeDirectory: String

    public init(selectedTabDirectory: String?, selectedProjectPath: String?, projectsFolder: String?, homeDirectory: String) {
        self.selectedTabDirectory = selectedTabDirectory
        self.selectedProjectPath = selectedProjectPath
        self.projectsFolder = projectsFolder
        self.homeDirectory = homeDirectory
    }
}

public enum AskDirectory {
    public static func resolve(_ candidates: AskDirectoryCandidates, exists: (String) -> Bool = defaultExists) -> String {
        let ordered = [candidates.selectedTabDirectory, candidates.selectedProjectPath, candidates.projectsFolder]
        for candidate in ordered {
            if let candidate, !candidate.isEmpty, exists(candidate) { return candidate }
        }
        return candidates.homeDirectory
    }

    public static func defaultExists(_ path: String) -> Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) && isDirectory.boolValue
    }
}
