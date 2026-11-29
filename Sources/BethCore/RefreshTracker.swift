import Foundation

struct RefreshTracker {
    private var counter = 0
    private var appliedTokens: [String: Int] = [:]
    private var inFlight = Set<String>()
    private var dirty = Set<String>()

    mutating func nextToken() -> Int {
        counter += 1
        return counter
    }

    mutating func begin(path: String) -> Bool {
        guard inFlight.insert(path).inserted else {
            dirty.insert(path)
            return false
        }
        return true
    }

    mutating func finishPass(path: String) -> Bool {
        if dirty.remove(path) != nil {
            return true
        }
        inFlight.remove(path)
        return false
    }

    mutating func apply(_ repository: GitRepository, token: Int, to repositories: [GitRepository]) -> [GitRepository] {
        guard token > appliedTokens[repository.path, default: 0] else {
            return repositories
        }
        appliedTokens[repository.path] = token
        let others = repositories.filter { $0.path != repository.path }
        return ProjectScanner.sortedByName(others + [repository])
    }

    mutating func apply(scanned: [GitRepository], token: Int, to repositories: [GitRepository]) -> [GitRepository] {
        var byPath = Dictionary(repositories.map { ($0.path, $0) }) { first, _ in first }
        let scannedPaths = Set(scanned.map(\.path))
        for repository in scanned where token > appliedTokens[repository.path, default: 0] {
            appliedTokens[repository.path] = token
            byPath[repository.path] = repository
        }
        for path in Array(byPath.keys) where !scannedPaths.contains(path) && token > appliedTokens[path, default: 0] {
            appliedTokens[path] = token
            byPath[path] = nil
        }
        return ProjectScanner.sortedByName(Array(byPath.values))
    }

    mutating func reset() {
        appliedTokens = [:]
        inFlight = []
        dirty = []
    }
}
