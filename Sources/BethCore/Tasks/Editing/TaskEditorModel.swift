import Foundation
import Observation

public struct TaskEditorDependencies {
    public var makeClient: @MainActor () -> (any TaskEditingClient)?
    public var onChanged: @MainActor () async -> Void

    public init(makeClient: @escaping @MainActor () -> (any TaskEditingClient)?, onChanged: @escaping @MainActor () async -> Void) {
        self.makeClient = makeClient
        self.onChanged = onChanged
    }
}

@MainActor
@Observable
public final class TaskEditorModel {
    public let item: WorkItem
    public private(set) var details: TaskDetails?
    public private(set) var isWorking = false
    public private(set) var errorMessage: String?
    public var commentDraft = ""
    public var descriptionDraft: String?

    @ObservationIgnored private var originalDescription = ""
    @ObservationIgnored private let dependencies: TaskEditorDependencies

    public init(item: WorkItem, dependencies: TaskEditorDependencies) {
        self.item = item
        self.dependencies = dependencies
    }

    public var canPostComment: Bool {
        !isWorking && !commentDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public func load() async {
        await perform { client throws(TaskClientError) in
            details = try await client.details(for: item)
        }
    }

    public func beginEditingDescription() {
        guard let details else { return }
        originalDescription = details.description
        descriptionDraft = details.description
        errorMessage = nil
    }

    public func postComment() async {
        guard canPostComment else { return }
        let text = commentDraft
        await perform { client throws(TaskClientError) in
            try await client.addComment(text, to: item)
            commentDraft = ""
            details = try await client.details(for: item)
            await dependencies.onChanged()
        }
    }

    public func saveDescription() async {
        guard let draft = descriptionDraft else { return }
        await perform { client throws(TaskClientError) in
            let current = try await client.details(for: item)
            guard current.description == originalDescription else {
                details = current
                throw .remote(
                    message: "The description changed on \(item.source.displayName) while you were editing. Copy your text, cancel and edit again.")
            }
            try await client.updateDescription(draft, of: item)
            descriptionDraft = nil
            details = try await client.details(for: item)
            await dependencies.onChanged()
        }
    }

    public func setStatus(_ option: TaskStatusOption) async {
        await perform { client throws(TaskClientError) in
            try await client.setStatus(option, of: item)
            details = try await client.details(for: item)
            await dependencies.onChanged()
        }
    }

    private func perform(_ work: (any TaskEditingClient) async throws(TaskClientError) -> Void) async {
        guard !isWorking else { return }
        guard let client = dependencies.makeClient() else {
            errorMessage = TaskClientError.missingToken.message
            return
        }
        isWorking = true
        errorMessage = nil
        defer { isWorking = false }
        do {
            try await work(client)
        } catch {
            errorMessage = error.message
        }
    }
}
