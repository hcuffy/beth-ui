import Foundation

public enum ProjectFolderError: Error, Equatable {
    case empty
    case tooBroad
}

public enum ProjectFolderPolicy {
    public static func validated(_ rawPath: String) throws(ProjectFolderError) -> String {
        let trimmed = rawPath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw .empty }
        let standardized = URL(fileURLWithPath: (trimmed as NSString).expandingTildeInPath).standardizedFileURL.path
        let resolved = GitChangeMatcher.normalized(standardized)
        let forbidden = Set(["/"] + homeDirectories.flatMap { [$0, GitChangeMatcher.normalized($0)] })
        guard !forbidden.contains(standardized), !forbidden.contains(resolved) else { throw .tooBroad }
        return standardized
    }

    public static func message(for error: ProjectFolderError) -> String {
        switch error {
        case .empty: "Enter a folder path."
        case .tooBroad: "Choose a project folder, not / or your home folder itself."
        }
    }

    private static var homeDirectories: [String] {
        [NSHomeDirectory(), FileManager.default.homeDirectoryForCurrentUser.path]
    }
}
