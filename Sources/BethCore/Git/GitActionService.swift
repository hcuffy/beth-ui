import Foundation

public struct GitActionService: Sendable {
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

    public func perform(_ action: GitAction, in repository: GitRepository) async -> GitActionOutcome {
        if let refusal = Self.refusal(for: repository) {
            return .refused(refusal)
        }
        var pushRemote = GitRepositoryQueries.fallbackRemoteName
        if action.pushedBranch != nil {
            do {
                pushRemote = try await resolvedRemote(in: repository)
            } catch {
                return .refused(error.message)
            }
        }
        let arguments: [String]
        do {
            arguments = action == .push ? try await upstreamArguments(in: repository) : try action.arguments(pushRemote: pushRemote)
        } catch {
            return .refused(Self.message(for: error))
        }
        if action.isPush, let blocked = await blockedPushBranch(for: action, in: repository) {
            return .refused(GitPushPolicy.message(for: blocked))
        }
        return await run(arguments, path: repository.path, timeout: action.timeout)
    }

    public func blockedPushBranch(for action: GitAction, in repository: GitRepository) async -> String? {
        var candidates: [String] = []
        var remote = GitRepositoryQueries.fallbackRemoteName
        if let branch = action.pushedBranch {
            candidates.append(branch)
            remote = (try? await resolvedRemote(in: repository)) ?? remote
        } else {
            candidates.append(repository.currentBranch)
            if let target = await upstreamTarget(in: repository) {
                candidates.append(target.destination)
                remote = target.remote
            }
        }
        let remoteHead = await query(["symbolic-ref", "--short", "refs/remotes/\(remote)/HEAD"], path: repository.path)
        let remoteDefault = remoteHead.flatMap { GitPushPolicy.branchName(fromRemoteReference: $0, remote: remote) }
        return await pushPolicy().blockedBranch(candidates: candidates, remoteDefault: remoteDefault)
    }

    private func resolvedRemote(in repository: GitRepository) async throws(GitRemoteError) -> String {
        try await GitRepositoryQueries(runner: runnerFactory(GitActionTimeout.local)).resolveRemote(path: repository.path)
    }

    public func upstreamTarget(in repository: GitRepository) async -> GitPushTarget? {
        let branch = repository.currentBranch
        guard GitRefValidator.isValidBranchName(branch) else { return nil }
        async let remote = query(["config", "--get", "branch.\(branch).remote"], path: repository.path)
        async let merge = query(["config", "--get", "branch.\(branch).merge"], path: repository.path)
        return GitPushTarget.upstream(source: branch, remote: await remote, mergeReference: await merge)
    }

    private func upstreamArguments(in repository: GitRepository) async throws(GitActionError) -> [String] {
        guard let target = await upstreamTarget(in: repository) else { throw .missingUpstream }
        return target.arguments
    }

    private func query(_ arguments: [String], path: String) async -> String? {
        let request = GitInvocation.request(arguments, path: path)
        guard let result = try? await runnerFactory(GitActionTimeout.local).run(request), result.exitCode == 0 else { return nil }
        let output = result.standardOutput.trimmingCharacters(in: .whitespacesAndNewlines)
        return output.isEmpty ? nil : output
    }

    public func run(_ arguments: [String], path: String, timeout: TimeInterval = GitActionTimeout.local) async -> GitActionOutcome {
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
        case .missingUpstream: "This branch has no upstream branch on a remote. Use Push to origin instead."
        }
    }
}
