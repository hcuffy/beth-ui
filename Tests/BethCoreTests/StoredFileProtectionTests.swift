import Foundation
import Testing

@testable import BethCore

@MainActor
struct StoredFileProtectionTests {
    nonisolated static let cases: [(String, StoredFileProblem)] = [
        ("not json", .damaged), (#"{"version":1,"tasks":5,"records":5}"#, .damaged), (#"{"version":99,"items":[]}"#, .newerVersion),
    ]

    private func makePaths() throws -> BethSupportPaths {
        let directory = NSTemporaryDirectory() + "beth-stored-\(UUID().uuidString)"
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        return BethSupportPaths(directory: directory)
    }

    private func text(_ path: String) throws -> String {
        try String(contentsOfFile: path, encoding: .utf8)
    }

    @Test(arguments: cases)
    func localTasksAreNeverOverwritten(contents: String, problem: StoredFileProblem) throws {
        let paths = try makePaths()
        defer { try? FileManager.default.removeItem(atPath: paths.directory) }
        try contents.write(toFile: paths.localTasks, atomically: true, encoding: .utf8)
        let storage = LocalTaskStorage(paths: paths)
        #expect(throws: problem) { try storage.load() }
        #expect(throws: problem) { try storage.save([]) }
        let store = LocalTasksStore(storage: storage)
        store.load()
        #expect(store.storageProblem == problem.message(path: paths.localTasks))
        #expect(throws: LocalTaskError.protectedFile(problem.message(path: paths.localTasks))) {
            try store.add(LocalTaskDraft(title: "New", origin: .remoteConnector))
        }
        #expect(try text(paths.localTasks) == contents)
    }

    @Test(arguments: cases)
    func inboxTriageIsNeverOverwritten(contents: String, problem: StoredFileProblem) throws {
        let paths = try makePaths()
        defer { try? FileManager.default.removeItem(atPath: paths.directory) }
        try contents.write(toFile: paths.inboxTriage, atomically: true, encoding: .utf8)
        let storage = InboxTriageStorage(paths: paths)
        #expect(throws: problem) { try storage.load(now: Date()) }
        #expect(throws: problem) { try storage.save(.empty, now: Date()) }
        let store = InboxStore(storage: storage)
        store.restore(id: "a")
        store.observe(InboxIssueObservation(issues: [], loadedSources: [.github]))
        #expect(store.storageProblem == problem.message(path: paths.inboxTriage))
        #expect(try text(paths.inboxTriage) == contents)
    }

    @Test func aFileDamagedAfterLoadingIsReportedOnSave() throws {
        let paths = try makePaths()
        defer { try? FileManager.default.removeItem(atPath: paths.directory) }
        let tasks = LocalTasksStore(storage: LocalTaskStorage(paths: paths))
        let task = try tasks.add(LocalTaskDraft(title: "Kept", origin: .remoteConnector))
        let inbox = InboxStore(storage: InboxTriageStorage(paths: paths))
        inbox.load()
        try "not json".write(toFile: paths.localTasks, atomically: true, encoding: .utf8)
        try "not json".write(toFile: paths.inboxTriage, atomically: true, encoding: .utf8)
        tasks.complete(id: task.id)
        inbox.observe(InboxIssueObservation(issues: [], loadedSources: [.github]))
        #expect(tasks.storageProblem == StoredFileProblem.damaged.message(path: paths.localTasks))
        #expect(inbox.storageProblem == StoredFileProblem.damaged.message(path: paths.inboxTriage))
        #expect(try text(paths.localTasks) == "not json")
        #expect(try text(paths.inboxTriage) == "not json")
    }

    @Test func anUnreadableFileIsReportedAndKept() throws {
        let paths = try makePaths()
        defer { try? FileManager.default.removeItem(atPath: paths.directory) }
        try FileManager.default.createDirectory(atPath: paths.localTasks, withIntermediateDirectories: true)
        #expect(throws: StoredFileProblem.unreadable) { try LocalTaskStorage(paths: paths).load() }
        #expect(throws: StoredFileProblem.unreadable) { try LocalTaskStorage(paths: paths).save([]) }
    }
}
