import Foundation

public struct ProjectScanOptions: Sendable, Equatable {
    public static let defaultDirectoryCap = 2000

    public let depth: Int
    public let directoryCap: Int

    public init(depth: Int = ProjectPreferences.defaultScanDepth, directoryCap: Int = ProjectScanOptions.defaultDirectoryCap) {
        self.depth = ProjectPreferences.clamped(depth)
        self.directoryCap = max(1, directoryCap)
    }
}

struct ProjectTreeWalker: Sendable {
    static let skippedFolderNames: Set<String> = ["node_modules", "Pods", ".build", "build", "vendor"]

    let options: ProjectScanOptions

    func repositoryPaths(in folderPath: String) -> [String] {
        let root = URL(fileURLWithPath: folderPath)
        var visited: Set<String> = [root.resolvingSymlinksInPath().path]
        var found: [String] = []
        var level = [root]
        var listedCount = 0
        for _ in 0..<options.depth {
            var next: [URL] = []
            for directory in level {
                guard !Task.isCancelled, listedCount < options.directoryCap else { return found.sorted() }
                listedCount += 1
                for entry in children(of: directory) where visited.insert(entry.resolvingSymlinksInPath().path).inserted {
                    if Self.hasGitEntry(entry) {
                        found.append(entry.path)
                    } else {
                        next.append(entry)
                    }
                }
            }
            level = next
        }
        return found.sorted()
    }

    private func children(of directory: URL) -> [URL] {
        let entries = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        return entries.sorted { $0.path < $1.path }.filter(Self.isScannableFolder)
    }

    private static func isScannableFolder(_ url: URL) -> Bool {
        let name = url.lastPathComponent
        guard !name.hasPrefix("."), !skippedFolderNames.contains(name) else { return false }
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) && isDirectory.boolValue
    }

    private static func hasGitEntry(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.appendingPathComponent(".git").path)
    }
}
