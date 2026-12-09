import Foundation
import Observation

@MainActor
@Observable
public final class TaskAssistantModel {
    public private(set) var messages: [TaskAssistantMessage] = []
    public private(set) var pendingPrompt: String?
    public private(set) var isAsking = false
    public private(set) var errorMessage: String?
    public var question = ""

    @ObservationIgnored private let service: any TaskAssisting

    public init(service: any TaskAssisting = TaskAssistantService()) {
        self.service = service
    }

    public var canAsk: Bool {
        !isAsking && !question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public func prepare(_ context: TaskAssistantContext) {
        guard canAsk else { return }
        let prompt = TaskAssistantPrompt.build(context, history: messages, question: question)
        guard !SecretDetector.containsSecretLikeValue(prompt) else {
            errorMessage = "Not sent: the task text or your question looks like it contains a secret."
            return
        }
        errorMessage = nil
        pendingPrompt = prompt
    }

    public func discard() {
        pendingPrompt = nil
    }

    public func send(modelId: String?) async {
        guard let prompt = pendingPrompt, !isAsking else { return }
        pendingPrompt = nil
        let asked = question
        messages.append(TaskAssistantMessage(isFromUser: true, text: asked))
        question = ""
        isAsking = true
        defer { isAsking = false }
        do {
            let reply = try await service.answer(prompt: prompt, modelId: modelId)
            messages.append(TaskAssistantMessage(isFromUser: false, text: reply))
        } catch {
            errorMessage = error.message
            messages.removeLast()
            question = asked
        }
    }
}
