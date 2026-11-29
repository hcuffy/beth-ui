import Foundation

public enum RepositoryOperationDetector {
    public static func gitDirectory(forRepositoryAt path: String) -> String? {
        ProjectScanner.gitDirectory(forRepositoryAt: path)
    }

    public static func detect(repositoryPath: String) -> RepositoryOperation? {
        gitDirectory(forRepositoryAt: repositoryPath).flatMap { detect(gitDirectory: $0) }
    }

    public static func detect(gitDirectory: String) -> RepositoryOperation? {
        func exists(_ name: String) -> Bool {
            FileManager.default.fileExists(atPath: gitDirectory + "/" + name)
        }
        if exists("rebase-merge") || (exists("rebase-apply") && !exists("rebase-apply/applying")) {
            return .rebase
        }
        if exists("MERGE_HEAD") {
            return .merge
        }
        if exists("CHERRY_PICK_HEAD") {
            return .cherryPick
        }
        if exists("REVERT_HEAD") {
            return .revert
        }
        return nil
    }
}
