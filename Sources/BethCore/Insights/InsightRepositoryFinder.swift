import Foundation

enum InsightRepositoryFinder {
    static let maximumDepth = 4
    static let maximumRepositories = 200
    static let maximumDirectories = 5000

    static func find(roots: [String], fileSystem: InsightGuardedFileSystem) -> [String] {
        var repositories: [String] = []
        var seen: Set<String> = []
        var visited = 0
        for root in roots {
            var level = [root]
            for depth in 0...maximumDepth {
                var next: [String] = []
                for directory in level {
                    guard !Task.isCancelled, visited < maximumDirectories, repositories.count < maximumRepositories else { return repositories }
                    visited += 1
                    let listing = fileSystem.listRepositoryCandidates(directory: directory)
                    if listing.hasGitEntry {
                        if seen.insert(directory).inserted { repositories.append(directory) }
                        continue
                    }
                    guard depth < maximumDepth else { continue }
                    for name in listing.allowedNames where !InsightSkillsSource.skippedFolders.contains(name) {
                        let child = directory + "/" + name
                        if fileSystem.isDirectory(at: child) { next.append(child) }
                    }
                }
                level = next
            }
        }
        return repositories
    }
}
