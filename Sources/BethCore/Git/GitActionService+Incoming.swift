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
            return "This would bring in a nested repository that can run programs, so Beth did nothing: \(found)"
        } catch let refusal as GitRefusal {
            return "Beth did nothing, because \(refusal.message). Finish it in a terminal if you trust it."
        } catch {
            return "Beth could not check what this would bring in, so it did nothing."
        }
    }

    private func stateRevisions(for action: GitAction, path: String) async throws -> [String] {
        switch action {
        case .continueOperation: try await operationState(path: path).continuationRevisions()
        case .abortOperation: try await operationState(path: path).autostashRevisions()
        default: []
        }
    }

    private func operationState(path: String) async throws(GitRefusal) -> OperationState {
        guard let gitDirectory = await query(["rev-parse", "--path-format=absolute", "--git-dir"], path: path) else {
            throw GitRefusal(message: "the git folder cannot be found")
        }
        return OperationState(gitDirectory: gitDirectory)
    }
}
