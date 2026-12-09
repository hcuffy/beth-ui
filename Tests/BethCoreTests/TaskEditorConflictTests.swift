import Foundation
import Synchronization
import Testing

@testable import BethCore

private final class EditingClient: TaskEditingClient {
    let source = TaskSource.linear
    let description = Mutex("first")
    let written = Mutex<[String]>([])

    func currentAccount() async throws(TaskClientError) -> TaskAccount { TaskAccount(login: "a", displayName: "a") }
    func assignedItems() async throws(TaskClientError) -> [WorkItem] { [] }
    func details(for item: WorkItem) async throws(TaskClientError) -> TaskDetails {
        TaskDetails(description: description.withLock { $0 }, status: "Todo", statusOptions: [], comments: [])
    }
    func addComment(_ text: String, to item: WorkItem) async throws(TaskClientError) {}
    func updateDescription(_ text: String, of item: WorkItem) async throws(TaskClientError) {
        written.withLock { $0.append(text) }
    }
    func setStatus(_ option: TaskStatusOption, of item: WorkItem) async throws(TaskClientError) {}
}

@MainActor
struct TaskEditorConflictTests {
    @Test func doesNotOverwriteADescriptionThatChangedElsewhere() async throws {
        let client = EditingClient()
        let dependencies = TaskEditorDependencies(makeClient: { client }, onChanged: {})
        let editor = TaskEditorModel(item: try LabelSamples.item("ENG-1"), dependencies: dependencies)
        await editor.load()
        editor.beginEditingDescription()
        editor.descriptionDraft = "mine"
        client.description.withLock { $0 = "theirs" }
        await editor.saveDescription()
        #expect(client.written.withLock { $0 }.isEmpty)
        #expect(editor.descriptionDraft == "mine")
        #expect(editor.errorMessage != nil)

        editor.beginEditingDescription()
        editor.descriptionDraft = "merged"
        await editor.saveDescription()
        #expect(client.written.withLock { $0 } == ["merged"])
        #expect(editor.descriptionDraft == nil)
    }
}
