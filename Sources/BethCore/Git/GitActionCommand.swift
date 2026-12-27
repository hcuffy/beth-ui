import Foundation

public enum GitActionTimeout {
    public static let network: TimeInterval = 120
    public static let local: TimeInterval = 30
}

extension GitAction {
    public var timeout: TimeInterval {
        usesNetwork ? GitActionTimeout.network : GitActionTimeout.local
    }

    public func arguments() throws(GitActionError) -> [String] {
        try arguments(pushRemote: GitRepositoryQueries.fallbackRemoteName)
    }

    public func arguments(pushRemote: String) throws(GitActionError) -> [String] {
        switch self {
        case .pull: return ["pull", "--no-autostash", "--ff-only"]
        case .pullRebase: return ["pull", "--no-autostash", "--rebase"]
        case .push: throw .missingUpstream
        case .pushToOrigin(let branch):
            guard GitRefValidator.isValidBranchName(branch) else { throw .invalidBranch(branch) }
            return ["push", "-u", try Self.remoteName(pushRemote), GitPushTarget.refspec(source: branch, destination: branch)]
        case .stash(let request):
            var arguments = ["stash", "push"]
            if request.includesUntracked {
                arguments.append("--include-untracked")
            }
            let message = request.message.trimmingCharacters(in: .whitespacesAndNewlines)
            if !message.isEmpty {
                arguments += ["-m", message]
            }
            return arguments
        case .stashApply(let index): return ["stash", "apply", "--quiet", try Self.stashReference(index)]
        case .stashPop(let index): return ["stash", "pop", "--quiet", try Self.stashReference(index)]
        case .stashDrop(let index): return ["stash", "drop", try Self.stashReference(index)]
        case .resetSoft(let target): return ["reset", "--soft", "--end-of-options", try Self.validatedTarget(target)]
        case .resetHard(let target): return ["reset", "--hard", "--end-of-options", try Self.validatedTarget(target)]
        case .continueOperation(let operation): return [operation.commandName, "--continue"]
        case .abortOperation(let operation): return [operation.commandName, "--abort"]
        case .fetchRemote(let remote): return ["fetch", try Self.remoteName(remote), "--prune"]
        case .switchToNewBranch(let branch, let defaultBranch, let remote):
            let base = try Self.remoteReference(defaultBranch, remote: remote)
            return ["switch", "--quiet", "--no-track", "-c", try Self.newBranch(branch), "--end-of-options", base]
        case .addWorktree(let request):
            guard request.path.hasPrefix("/"), !request.path.contains("\0") else { throw .invalidTarget(request.path) }
            let branch = try Self.newBranch(request.branch)
            let base = try Self.remoteReference(request.defaultBranch, remote: request.remote)
            return ["worktree", "add", "--no-track", "-b", branch, "--end-of-options", request.path, base]
        }
    }

    var needsIncomingCheck: Bool {
        switch self {
        case .continueOperation, .abortOperation, .pull, .pullRebase: true
        default: !incomingRevisions.isEmpty
        }
    }

    var incomingRevisions: [String] {
        switch self {
        case .stashApply(let index), .stashPop(let index):
            guard let stash = try? Self.stashReference(index) else { return [] }
            return [stash, stash + "^2", stash + "^3"]
        case .switchToNewBranch(_, let defaultBranch, let remote):
            return (try? Self.remoteReference(defaultBranch, remote: remote)).map { [$0] } ?? []
        default: return []
        }
    }

    private static func stashReference(_ index: Int) throws(GitActionError) -> String {
        guard index >= 0 else { throw .invalidStashIndex(index) }
        return "stash@{\(index)}"
    }

    private static func newBranch(_ name: String) throws(GitActionError) -> String {
        guard GitRefValidator.isValidBranchName(name) else { throw .invalidBranch(name) }
        return name
    }

    private static func remoteName(_ name: String) throws(GitActionError) -> String {
        guard GitRemoteName.isValid(name) else { throw .invalidRemote(name) }
        return name
    }

    private static func remoteReference(_ defaultBranch: String, remote: String) throws(GitActionError) -> String {
        guard GitRefValidator.isValidBranchName(defaultBranch) else { throw .invalidBranch(defaultBranch) }
        return "\(try remoteName(remote))/\(defaultBranch)"
    }

    private static func validatedTarget(_ target: String) throws(GitActionError) -> String {
        guard GitRefValidator.isValidResetTarget(target) else { throw .invalidTarget(target) }
        return target
    }
}

extension GitInvocation {
    public static let defaultSshCommand = "ssh -o BatchMode=yes"
    public static let writeSafetyArguments = ["-c", "core.pager=cat", "-c", "core.fsmonitor=false", "-c", "submodule.recurse=false"]

    public static func userEnvironment(inherited: [String: String] = ProcessInfo.processInfo.environment) -> [String: String] {
        let existing = inherited["GIT_SSH_COMMAND"]
        return [
            "GIT_TERMINAL_PROMPT": "0",
            "GIT_SSH_COMMAND": existing.flatMap { $0.isEmpty ? nil : $0 } ?? defaultSshCommand,
            "GIT_EDITOR": "true",
            "GIT_SEQUENCE_EDITOR": "true",
            "GIT_MERGE_AUTOEDIT": "no",
            "GCM_INTERACTIVE": "never",
            "LC_ALL": "C",
        ]
    }

    public static func userRequest(_ arguments: [String], path: String, inherited: [String: String] = ProcessInfo.processInfo.environment)
        -> CommandRequest
    {
        var request = CommandRequest(
            executable: executable, arguments: writeSafetyArguments + arguments, workingDirectory: path)
        request.environmentOverrides = userEnvironment(inherited: inherited)
        return request
    }

    public static func isAuthenticationFailure(_ message: String) -> Bool {
        let lowered = message.lowercased()
        let markers = [
            "authentication failed", "could not read username", "could not read password", "terminal prompts disabled",
            "permission denied (publickey", "host key verification failed", "invalid username or password",
        ]
        return markers.contains { lowered.contains($0) }
    }
}
