import Foundation
import Testing

@testable import BethCore

@MainActor
struct LocalTasksTests {
    private let now = InboxFixtures.base

    private func makeStorage() -> (LocalTaskStorage, BethSupportPaths) {
        let paths = BethSupportPaths(directory: NSTemporaryDirectory() + "beth-local-tasks-" + UUID().uuidString)
        return (LocalTaskStorage(paths: paths), paths)
    }

    @Test func validatorCleansTitleAndNote() throws {
        let cleaned = try LocalTaskValidator.validated(LocalTaskDraft(title: "  a\n\tb\u{7} ", note: "  x\ny\u{1B}  ", origin: .remoteConnector))
        #expect(cleaned.title == "a b")
        #expect(cleaned.note == "x\ny")
        #expect(try LocalTaskValidator.validated(LocalTaskDraft(title: "a", note: " \n ", origin: .remoteConnector)).note == nil)
    }

    @Test func validatorRefusesBadValues() {
        #expect(throws: LocalTaskValidationError.emptyTitle) {
            try LocalTaskValidator.validated(LocalTaskDraft(title: " \n", origin: .remoteConnector))
        }
        let longTitle = LocalTaskDraft(title: String(repeating: "x", count: 201), origin: .remoteConnector)
        #expect(throws: LocalTaskValidationError.titleTooLong) { try LocalTaskValidator.validated(longTitle) }
        let longNote = LocalTaskDraft(title: "a", note: String(repeating: "x", count: 2001), origin: .remoteConnector)
        #expect(throws: LocalTaskValidationError.noteTooLong) { try LocalTaskValidator.validated(longNote) }
        let secret = LocalTaskDraft(title: "token ghp_" + String(repeating: "a1B2c3D4", count: 5), origin: .remoteConnector)
        #expect(throws: LocalTaskValidationError.secretLike) { try LocalTaskValidator.validated(secret) }
        #expect(!LocalTaskValidationError.secretLike.message.isEmpty)
        let edge = LocalTaskDraft(title: String(repeating: "x", count: 200), note: String(repeating: "y", count: 2000), origin: .remoteConnector)
        #expect((try? LocalTaskValidator.validated(edge)) != nil)
    }

    @Test func storageRoundTripsWithRestrictedPermissions() throws {
        let (storage, paths) = makeStorage()
        defer { try? FileManager.default.removeItem(atPath: paths.directory) }
        #expect(try storage.load().isEmpty)
        let tasks = [LocalTask(id: "a", title: "A", note: "n", createdAt: now, origin: .remoteConnector)]
        try storage.save(tasks)
        #expect(try storage.load() == tasks)
        let file = try FileManager.default.attributesOfItem(atPath: paths.localTasks)
        #expect((file[.posixPermissions] as? Int) == 0o600)
        let folder = try FileManager.default.attributesOfItem(atPath: paths.directory)
        #expect((folder[.posixPermissions] as? Int) == 0o700)
    }

    @Test func corruptFileIsReported() throws {
        let (storage, paths) = makeStorage()
        defer { try? FileManager.default.removeItem(atPath: paths.directory) }
        try FileManager.default.createDirectory(atPath: paths.directory, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: URL(fileURLWithPath: paths.localTasks))
        #expect(throws: StoredFileProblem.damaged) { try storage.load() }
    }

    @Test func storeAddsNewestFirstPersistsAndCompletes() throws {
        let (storage, paths) = makeStorage()
        defer { try? FileManager.default.removeItem(atPath: paths.directory) }
        let store = LocalTasksStore(storage: storage).loaded()
        let first = try store.add(LocalTaskDraft(title: "First", origin: .remoteConnector), now: now)
        let second = try store.add(LocalTaskDraft(title: "Second", origin: .remoteConnector), now: now.addingTimeInterval(60))
        #expect(store.tasks.map(\.id) == [second.id, first.id])
        #expect(LocalTasksStore(storage: storage).loaded().tasks.map(\.id) == [second.id, first.id])
        store.complete(id: second.id)
        #expect(store.tasks.map(\.id) == [first.id])
        #expect(try storage.load().map(\.id) == [first.id])
    }

    @Test func storeEnforcesTheCapAndValidation() throws {
        let store = LocalTasksStore()
        for index in 0..<LocalTaskValidator.maximumTasks { try store.add(LocalTaskDraft(title: "t\(index)", origin: .remoteConnector), now: now) }
        #expect(throws: LocalTaskError.tooManyTasks) { try store.add(LocalTaskDraft(title: "x", origin: .remoteConnector)) }
        store.complete(id: store.tasks[0].id)
        #expect((try? store.add(LocalTaskDraft(title: "x", origin: .remoteConnector))) != nil)
        #expect(throws: LocalTaskError.invalid(.emptyTitle)) { try store.add(LocalTaskDraft(title: "", origin: .remoteConnector)) }
    }

    @Test func inboxEntriesForLocalTasks() {
        let task = LocalTask(id: "abc", title: "Buy milk", note: "2 litres", createdAt: now, origin: .remoteConnector)
        let review = InboxFixtures.workItem(kind: .reviewRequest)
        let entries = InboxBuilder.entries(InboxSources(agents: [], workItems: [review], slackItems: [InboxFixtures.mention()], localTasks: [task]))
        #expect(entries.map(\.reason) == [.reviewRequested, .localTask, .slackMention])
        let entry = entries[1]
        #expect(entry.id == "local:abc")
        #expect(entry.date == now)
        #expect(entry.revision == "created")
        #expect(entry.content == .localTask(task))
        #expect(InboxGroup(reason: .localTask) == .localTasks)
        #expect(InboxSummary.line(entries)?.contains("1 task") == true)
        #expect(InboxFilter.filtered(entries, matching: "milk").map(\.id) == ["local:abc"])
        #expect(InboxFilter.filtered(entries, matching: "litres").map(\.id) == ["local:abc"])
    }

    @Test func todaySummaryCountsAndNamesLocalTasks() {
        let task = LocalTask(id: "abc", title: "Buy milk", note: nil, createdAt: now, origin: .remoteConnector)
        let entries = InboxBuilder.entries(InboxSources(agents: [], workItems: [], slackItems: [], localTasks: [task]))
        let input = ConnectorTodayInput(now: now, agenda: nil, entries: entries, timer: nil)
        let counts = ConnectorTodayBuilder.value(from: input, detail: .countsOnly)
        #expect(counts["inbox"]?["groups"]?["localTasks"] == .number(1))
        #expect(!counts.renderedText.contains("Buy milk"))
        let titles = ConnectorTodayBuilder.value(from: input, detail: .withTitles)
        #expect(titles["inbox"]?["items"]?.arrayValue?.first?["title"]?.stringValue == "Buy milk")
    }
}
