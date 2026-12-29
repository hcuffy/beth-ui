import Foundation

extension ConflictResolverModel {
    public var isAiAvailable: Bool {
        environment.settings.aiResolveEnabled && document?.isMergeable == true && !isSelectedResolved && unresolvedCount > 0
    }

    public func requestAiResolve() {
        guard isAiAvailable, aiState != .running, let session, let path = selectedPath else { return }
        switch AIResolveGuard.check(path: path, inputs: AIResolvePrompt.inputs(from: session)) {
        case .success(let summary):
            aiState = .idle
            aiConfirmation = summary
        case .failure(let refusal):
            aiState = .failed(refusal.message)
        }
    }

    public func cancelAiConfirmation() {
        aiConfirmation = nil
    }

    public func confirmAiResolve() {
        aiConfirmation = nil
        startAiResolve()
    }

    private func startAiResolve() {
        guard isAiAvailable, aiState != .running, let session, let path = selectedPath else { return }
        let inputs = AIResolvePrompt.inputs(from: session)
        guard case .success = AIResolveGuard.check(path: path, inputs: inputs), let file = selectedEntry?.file else { return }
        let prompt = AIResolvePrompt.build(path: path, labels: labels, chunks: inputs)
        let modelId = environment.settings.modelId(for: .background)
        let validIndexes = Set(inputs.map(\.index))
        let service = environment.aiService
        aiState = .running
        aiTask = Task { [weak self] in
            let result: Result<[AIProposal], AIResolveError>
            do {
                result = .success(try await service.resolve(prompt: prompt, modelId: modelId, validIndexes: validIndexes))
            } catch let error as AIResolveError {
                result = .failure(error)
            } catch {
                result = .failure(.launchFailed(error.localizedDescription))
            }
            guard !Task.isCancelled, let self else { return }
            finishAiResolve(result, file: file)
        }
    }

    public func cancelAiResolve() {
        aiTask?.cancel()
        aiTask = nil
        aiState = .idle
    }

    func finishAiResolve(_ result: Result<[AIProposal], AIResolveError>, file: UnmergedFile) {
        aiTask = nil
        switch result {
        case .success(let proposals):
            if !entries.contains(where: { $0.file == file && $0.isResolved }), var target = sessions[file] {
                target.setProposals(proposals)
                sessions[file] = target
            }
            aiState = .idle
        case .failure(let error):
            aiState = .failed(error.message)
        }
    }
}
