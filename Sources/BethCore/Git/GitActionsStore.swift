import Foundation
import Observation

@MainActor
@Observable
public final class GitActionsStore {
    public private(set) var runningPath: String?
    public private(set) var runningTitle: String?
    public private(set) var report: GitActionReport?
    public private(set) var details: GitRepositoryDetails?
    public var sheet: GitSheet?
    public private(set) var conflictRequests: [String: Int] = [:]

    @ObservationIgnored public let service: GitActionService
    @ObservationIgnored public let queries: GitRepositoryQueries
    @ObservationIgnored private let onChanged: @MainActor @Sendable (String) async -> Void

    public init(service: GitActionService, queries: GitRepositoryQueries, onChanged: @escaping @MainActor @Sendable (String) async -> Void) {
        self.service = service
        self.queries = queries
        self.onChanged = onChanged
    }

    public var isBusy: Bool { runningPath != nil }

    public func isOperationInProgress(in repository: GitRepository) -> Bool {
        if let details, details.path == repository.path {
            return details.operation != nil
        }
        return RepositoryOperationDetector.detect(repositoryPath: repository.path) != nil
    }

    public func run(_ action: GitAction, in repository: GitRepository, confirmation: GitConfirmation? = nil) async {
        guard !isBusy else { return }
        runningPath = repository.path
        let title = action.title(for: confirmation?.pushTarget)
        runningTitle = title
        report = nil
        let outcome = await service.perform(action, in: repository, confirmation: confirmation)
        report = GitActionReport(path: repository.path, title: title, outcome: outcome)
        runningPath = nil
        runningTitle = nil
        await onChanged(repository.path)
        await loadDetails(for: repository)
    }

    public func confirmPush(_ preview: PushPreview, in repository: GitRepository) async {
        await run(preview.action, in: repository, confirmation: .push(preview.target))
    }

    public func confirmReset(_ model: GitResetModel, in repository: GitRepository) async {
        guard let snapshot = model.snapshot else { return }
        await run(model.action, in: repository, confirmation: .reset(snapshot))
    }

    public func confirmAbort(_ request: GitAbortRequest, in repository: GitRepository) async {
        await run(.abortOperation(request.operation), in: repository, confirmation: .abort)
    }

    public func clearReport() {
        report = nil
    }

    public func loadDetails(for repository: GitRepository) async {
        guard repository.errorMessage == nil, repository.trust != .needsApproval else {
            details = GitRepositoryDetails(path: repository.path, operation: nil, unmerged: [], stashes: [])
            return
        }
        let operation = RepositoryOperationDetector.detect(repositoryPath: repository.path)
        async let unmerged = queries.unmergedFiles(path: repository.path)
        async let stashes = queries.stashes(path: repository.path)
        let loaded = GitRepositoryDetails(path: repository.path, operation: operation, unmerged: await unmerged, stashes: await stashes)
        guard !Task.isCancelled else { return }
        details = loaded
    }

    public func presentPush(for repository: GitRepository) async {
        guard !isBusy, !repository.isDetached else { return }
        let hasUpstream = repository.aheadBehind != nil
        let action: GitAction = hasUpstream ? .push : .pushToOrigin(branch: repository.currentBranch)
        if let refusal = await service.writeRefusal(path: repository.path) {
            report = GitActionReport(path: repository.path, title: action.title, outcome: .refused(refusal))
            return
        }
        let target: GitPushTarget
        do {
            target = try await service.pushTarget(for: action, in: repository)
        } catch {
            report = GitActionReport(path: repository.path, title: action.title, outcome: .refused(error.message))
            return
        }
        if let blocked = await service.blockedPushBranch(for: target, path: repository.path) {
            report = GitActionReport(path: repository.path, title: action.title(for: target), outcome: .refused(GitPushPolicy.message(for: blocked)))
            return
        }
        let commits = await queries.commitsToPush(path: repository.path, hasUpstream: hasUpstream)
        let preview = PushPreview(
            path: repository.path,
            action: action,
            aheadCount: repository.aheadBehind?.ahead ?? commits.count,
            commits: commits,
            target: target
        )
        sheet = .push(preview)
    }

    public func presentReset(for repository: GitRepository, isHard: Bool) {
        guard !isBusy else { return }
        sheet = .reset(GitResetRequest(path: repository.path, isHard: isHard))
    }

    public func presentAbort(_ operation: RepositoryOperation, for repository: GitRepository) {
        guard !isBusy else { return }
        sheet = .abort(GitAbortRequest(path: repository.path, operation: operation))
    }

    public func requestConflicts(for repository: GitRepository) {
        conflictRequests[repository.path, default: 0] += 1
    }

    public func presentStash(for repository: GitRepository) {
        guard !isBusy else { return }
        sheet = .stash(path: repository.path)
    }
}
