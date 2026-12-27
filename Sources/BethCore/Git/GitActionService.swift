import Foundation

public struct GitActionService: Sendable {
    public var approvals: any RepositoryApprovals = NoRepositoryApprovals()
    private let runnerFactory: @Sendable (TimeInterval) -> any CommandRunner
    private let inheritedEnvironment: [String: String]
    private let pushPolicy: @Sendable () async -> GitPushPolicy

    public init(
        runnerFactory: @escaping @Sendable (TimeInterval) -> any CommandRunner = { ProcessCommandRunner(timeout: $0) },
        inheritedEnvironment: [String: String] = ProcessInfo.processInfo.environment,
        pushPolicy: @escaping @Sendable () async -> GitPushPolicy = { GitPushPolicy() }
    ) {
        self.runnerFactory = runnerFactory
        self.inheritedEnvironment = inheritedEnvironment
        self.pushPolicy = pushPolicy
    }

    public func perform(_ action: GitAction, in repository: GitRepository, confirmation: GitConfirmation? = nil) async -> GitActionOutcome {
        if let refusal = Self.refusal(for: repository) {
            return .refused(refusal)
        }
        if action.isPush {
            return await performPush(action, in: repository, confirmed: confirmation?.pushTarget)
        }
        if let snapshot = confirmation?.resetSnapshot, let refusal = await resetRefusal(since: snapshot, path: repository.path) {
            return .refused(refusal)
        }
        let arguments: [String]
        do {
            arguments = try action.arguments()
        } catch {
            return .refused(Self.message(for: error))
        }
        if let refusal = await incomingRefusal(for: action, path: repository.path) {
            return .refused(refusal)
        }
        return await run(arguments, path: repository.path, timeout: action.timeout)
    }

    private func incomingRefusal(for action: GitAction, path: String) async -> String? {
        let revisions = action.incomingRevisions
        guard !revisions.isEmpty else { return nil }
        if let refusal = await writeRefusal(path: path) {
            return refusal
        }
        let runner = runnerFactory(GitActionTimeout.local)
        do {
            let inspector = RepositoryRiskInspector { try await runner.run($0) }
            guard let risk = try await inspector.incomingRisk(path: path, revisions: revisions) else { return nil }
            let found = risk.findings.map(\.title).joined(separator: ", ")
            return "This would bring in a nested repository that can run programs, so Beth did nothing: \(found)"
        } catch {
            return "Beth could not check what this would bring in, so it did nothing."
        }
    }

    private func performPush(_ action: GitAction, in repository: GitRepository, confirmed: GitPushTarget?) async -> GitActionOutcome {
        let target: GitPushTarget
        do {
            target = try await pushTarget(for: action, in: repository)
        } catch {
            return .refused(error.message)
        }
        if let confirmed, confirmed != target {
            return .refused(GitPushTargetError.targetChanged.message)
        }
        if let blocked = await blockedPushBranch(for: target, path: repository.path) {
            return .refused(GitPushPolicy.message(for: blocked))
        }
        let arguments: [String]
        do {
            arguments = action == .push ? target.arguments : try action.arguments(pushRemote: target.remote)
        } catch {
            return .refused(Self.message(for: error))
        }
        return await run(arguments, path: repository.path, timeout: action.timeout)
    }

    public func pushTarget(for action: GitAction, in repository: GitRepository) async throws(GitPushTargetError) -> GitPushTarget {
        var target = try await branchTarget(for: action, in: repository)
        let arguments = ["remote", "get-url", "--push", "--all", target.remote]
        guard let urls = await query(arguments, path: repository.path) else { throw .unknownPushUrl(remote: target.remote) }
        target.pushUrls = urls.split(whereSeparator: \.isNewline).map(String.init)
        return target
    }

    private func branchTarget(for action: GitAction, in repository: GitRepository) async throws(GitPushTargetError) -> GitPushTarget {
        if let requested = action.pushedBranch, !GitRefValidator.isValidBranchName(requested) {
            throw .invalidBranch(requested)
        }
        guard let branch = await currentBranch(path: repository.path) else { throw .noCurrentBranch }
        guard GitRefValidator.isValidBranchName(branch) else { throw .invalidBranch(branch) }
        guard let requested = action.pushedBranch else {
            guard let target = await upstreamTarget(branch: branch, path: repository.path) else { throw .missingUpstream }
            return target
        }
        guard requested == branch else { throw .targetChanged }
        do {
            return GitPushTarget(remote: try await resolvedRemote(path: repository.path), source: branch, destination: branch)
        } catch {
            throw .remote(error)
        }
    }

    public func blockedPushBranch(for target: GitPushTarget, path: String) async -> String? {
        let remoteHead = await query(["symbolic-ref", "--short", "refs/remotes/\(target.remote)/HEAD"], path: path)
        let remoteDefault = remoteHead.flatMap { GitPushPolicy.branchName(fromRemoteReference: $0, remote: target.remote) }
        return await pushPolicy().blockedBranch(candidates: [target.source, target.destination], remoteDefault: remoteDefault)
    }

    public func writeRefusal(path: String) async -> String? {
        let runner = runnerFactory(GitActionTimeout.local)
        do {
            guard let risk = try await RepositoryRiskInspector(execute: { try await runner.run($0) }).inspect(path: path) else { return nil }
            return approvals.isApproved(path: path, fingerprint: risk.fingerprint)
                ? nil : "This repository's git settings changed and can run a program. Refresh Projects and approve it first."
        } catch {
            return "Beth could not check this repository's git settings, so it did nothing."
        }
    }

    public func currentBranch(path: String) async -> String? {
        guard let reference = await query(["symbolic-ref", "--quiet", "HEAD"], path: path), reference.hasPrefix(GitPushTarget.branchPrefix)
        else { return nil }
        return String(reference.dropFirst(GitPushTarget.branchPrefix.count))
    }

    private func resolvedRemote(path: String) async throws(GitRemoteError) -> String {
        try await GitRepositoryQueries(runner: runnerFactory(GitActionTimeout.local)).resolveRemote(path: path)
    }

    private func upstreamTarget(branch: String, path: String) async -> GitPushTarget? {
        async let remote = query(["config", "--get", "branch.\(branch).remote"], path: path)
        async let merge = query(["config", "--get", "branch.\(branch).merge"], path: path)
        return GitPushTarget.upstream(source: branch, remote: await remote, mergeReference: await merge)
    }

    func query(_ arguments: [String], path: String) async -> String? {
        let output = await rawOutput(arguments, path: path)?.trimmingCharacters(in: .whitespacesAndNewlines)
        return output?.isEmpty == false ? output : nil
    }

    func rawOutput(_ arguments: [String], path: String) async -> String? {
        let request = GitInvocation.request(arguments, path: path)
        guard let result = try? await runnerFactory(GitActionTimeout.local).run(request), result.exitCode == 0 else { return nil }
        return result.standardOutput
    }

    public func run(_ arguments: [String], path: String, timeout: TimeInterval = GitActionTimeout.local) async -> GitActionOutcome {
        if let refusal = await writeRefusal(path: path) {
            return .refused(refusal)
        }
        let request = GitInvocation.userRequest(arguments, path: path, inherited: inheritedEnvironment)
        do {
            let result = try await runnerFactory(timeout).run(request)
            let output = Self.combined(result)
            if result.exitCode == 0 {
                return .succeeded(output.isEmpty ? "Done." : output)
            }
            let detail = output.isEmpty ? "git exited with code \(result.exitCode)" : output
            return .failed(GitActionFailure(message: detail, needsCredentials: GitInvocation.isAuthenticationFailure(detail)))
        } catch CommandRunnerError.timedOut {
            return .failed(GitActionFailure(message: "git did not finish within \(Int(timeout)) seconds and was stopped.", needsCredentials: false))
        } catch CommandRunnerError.launchFailed(let detail) {
            return .failed(GitActionFailure(message: detail, needsCredentials: false))
        } catch CommandRunnerError.outputTooLarge {
            return .failed(GitActionFailure(message: "git printed more output than Beth reads and was stopped.", needsCredentials: false))
        } catch {
            return .failed(GitActionFailure(message: "The action was cancelled.", needsCredentials: false))
        }
    }

    public static func refusal(for repository: GitRepository) -> String? {
        if repository.errorMessage != nil {
            return "This repository could not be read."
        }
        if repository.trust == .needsApproval {
            return "Approve this repository first to run git actions."
        }
        return nil
    }

    private static func combined(_ result: CommandResult) -> String {
        let parts = [result.standardOutput, result.standardError].map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        return result.exitCode == 0
            ? parts.filter { !$0.isEmpty }.joined(separator: "\n") : parts.reversed().filter { !$0.isEmpty }.joined(separator: "\n")
    }

    private static func message(for error: GitActionError) -> String {
        switch error {
        case .invalidBranch(let name): "\"\(name)\" is not a valid branch name."
        case .invalidTarget(let target): "\"\(target)\" is not a valid commit."
        case .invalidRemote(let name): "\"\(name)\" is not a valid remote name."
        case .invalidStashIndex: "That stash entry is not valid."
        case .missingUpstream: GitPushTargetError.missingUpstream.message
        }
    }
}
