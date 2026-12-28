extension GitActionService {
    func incomingRefusal(for action: GitAction, path: String) async -> String? {
        guard action.needsIncomingCheck else { return nil }
        if let refusal = await writeRefusal(path: path) {
            return refusal
        }
        let runner = runnerFactory(GitActionTimeout.local)
        do {
            let revisions = action.incomingRevisions + (try await stateRevisions(for: action, path: path))
            let inspector = RepositoryRiskInspector { try await runner.run($0) }
            guard let risk = try await inspector.incomingRisk(path: path, revisions: revisions) else { return nil }
            let found = risk.findings.map(\.title).joined(separator: ", ")
            return "A nested repository that can run programs is in this folder or would be brought in, so Beth did nothing: \(found)"
        } catch let refusal as GitRefusal {
            return "Beth did nothing, because \(refusal.message). Finish it in a terminal if you trust it."
        } catch GitReadError.commandFailed(let detail) {
            return "Beth could not check the nested repositories, so it did nothing. \(detail)"
        } catch {
            return "Beth could not check what this would bring in, so it did nothing."
        }
    }

    func stateRevisions(for action: GitAction, path: String) async throws -> [String] {
        switch action {
        case .continueOperation: try await operationState(path: path).continuationRevisions()
        case .abortOperation: try await operationState(path: path).autostashRevisions()
        default: []
        }
    }

    private func mergeAutostash(path: String) async throws(GitRefusal) -> String? {
        let request = GitInvocation.request(["rev-parse", "--verify", "--quiet", "MERGE_AUTOSTASH"], path: path)
        let result = try? await runnerFactory(GitActionTimeout.local).run(request)
        switch result?.exitCode {
        case 0: return result?.standardOutput.trimmingCharacters(in: .whitespacesAndNewlines)
        case 1: return nil
        default: throw GitRefusal(message: "MERGE_AUTOSTASH cannot be read")
        }
    }

    private func operationState(path: String) async throws(GitRefusal) -> OperationState {
        guard let gitDirectory = await query(["rev-parse", "--path-format=absolute", "--git-dir"], path: path) else {
            throw GitRefusal(message: "the git folder cannot be found")
        }
        return OperationState(gitDirectory: gitDirectory, mergeAutostash: try await mergeAutostash(path: path))
    }
}
