import Foundation
import Observation

@MainActor
@Observable
public final class GitResetModel {
    public private(set) var commits: [CommitSummary] = []
    public private(set) var impact = ResetImpact(uncommittedFiles: [], leavingCommits: [])
    public private(set) var isLoading = true
    public var target = "HEAD~1" {
        didSet { Task { await loadImpact() } }
    }

    public let path: String
    public let isHard: Bool
    @ObservationIgnored private let queries: GitRepositoryQueries

    public init(request: GitResetRequest, queries: GitRepositoryQueries) {
        path = request.path
        isHard = request.isHard
        self.queries = queries
    }

    public var action: GitAction {
        isHard ? .resetHard(target: target) : .resetSoft(target: target)
    }

    public func load() async {
        commits = await queries.recentCommits(path: path)
        if let second = commits.dropFirst().first ?? commits.first {
            target = second.hash
        } else {
            await loadImpact()
        }
    }

    public func loadImpact() async {
        isLoading = true
        let requested = target
        let loaded = await queries.resetImpact(path: path, target: requested)
        guard requested == target else { return }
        impact = loaded
        isLoading = false
    }
}
