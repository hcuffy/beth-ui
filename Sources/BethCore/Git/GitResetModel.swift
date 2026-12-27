import Foundation
import Observation

@MainActor
@Observable
public final class GitResetModel {
    public private(set) var commits: [CommitSummary] = []
    public private(set) var impact = ResetImpact(uncommittedFiles: [], leavingCommits: [])
    public private(set) var isLoading = true
    public private(set) var snapshot: GitResetSnapshot?
    public private(set) var problem: String?
    public var target = "HEAD~1" {
        didSet { Task { await loadImpact() } }
    }

    public let path: String
    public let isHard: Bool
    @ObservationIgnored private let queries: GitRepositoryQueries
    @ObservationIgnored private let service: GitActionService

    public init(request: GitResetRequest, queries: GitRepositoryQueries, service: GitActionService) {
        path = request.path
        isHard = request.isHard
        self.queries = queries
        self.service = service
    }

    public var action: GitAction {
        isHard ? .resetHard(target: target) : .resetSoft(target: target)
    }

    public var canReset: Bool { !isLoading && snapshot != nil }

    public func load() async {
        do {
            snapshot = try await service.resetSnapshot(path: path)
        } catch {
            fail(error.message)
            return
        }
        commits = await queries.recentCommits(path: path)
        guard !commits.isEmpty else {
            fail("Beth could not read the commits of this repository, so it cannot reset.")
            return
        }
        if let second = commits.dropFirst().first ?? commits.first {
            target = second.hash
        } else {
            await loadImpact()
        }
    }

    public func loadImpact() async {
        isLoading = true
        let requested = target
        if let refusal = await service.writeRefusal(path: path) {
            fail(refusal)
            return
        }
        let loaded = await queries.resetImpact(path: path, target: requested)
        guard requested == target else { return }
        impact = loaded
        isLoading = false
    }

    private func fail(_ message: String) {
        problem = message
        snapshot = nil
        isLoading = false
    }
}
