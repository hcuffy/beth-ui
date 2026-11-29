import BethCore
import Foundation
import Testing

@MainActor
struct ProjectsStoreFolderTests {
    private func makeFolder(repositories: [String]) throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("beth-folder-\(UUID().uuidString)")
        for name in repositories {
            try FileManager.default.createDirectory(at: root.appendingPathComponent("\(name)/.git"), withIntermediateDirectories: true)
        }
        return root
    }

    private func slowRunner(log: RequestLog, delay: TimeInterval) -> FakeCommandRunner {
        FakeCommandRunner { request in
            log.record(request)
            Thread.sleep(forTimeInterval: delay)
            switch GitInvocation.subcommand(of: request) {
            case "config": return CommandResult(standardOutput: "", exitCode: 1)
            case "status": return CommandResult(standardOutput: GitFixtures.cleanStatus)
            case "for-each-ref": return CommandResult(standardOutput: GitFixtures.branches)
            default: return CommandResult(standardOutput: GitFixtures.worktrees)
            }
        }
    }

    @Test func refusesRootAndHomeFolder() async throws {
        let root = try makeFolder(repositories: [])
        let store = ProjectsStore(scanner: ProjectScanner(runner: GitFixtures.healthyRunner()), folderPath: root.path)
        await store.setFolder(path: "/")
        #expect(store.folderPath == root.path)
        #expect(store.folderMessage != nil)
        await store.setFolder(path: "~")
        #expect(store.folderPath == root.path)
        await store.setFolder(path: NSHomeDirectory() + "/")
        #expect(store.folderPath == root.path)
        #expect(store.repositories.isEmpty)
    }

    @Test func unsafeInitialFolderIsNeverScannedOrWatched() async {
        let log = RequestLog()
        let store = ProjectsStore(scanner: ProjectScanner(runner: slowRunner(log: log, delay: 0)), folderPath: NSHomeDirectory())
        await store.refresh()
        store.startWatching()
        #expect(log.requests.isEmpty)
        #expect(store.folderMessage != nil)
    }

    @Test func newFolderCancelsInFlightScanAndWins() async throws {
        let first = try makeFolder(repositories: ["old-one", "old-two", "old-three", "old-four"])
        let second = try makeFolder(repositories: ["fresh-one"])
        defer {
            try? FileManager.default.removeItem(at: first)
            try? FileManager.default.removeItem(at: second)
        }
        let store = ProjectsStore(
            scanner: ProjectScanner(runner: slowRunner(log: RequestLog(), delay: 0.05), concurrencyLimit: 1), folderPath: first.path)
        let slowScan = Task { await store.refresh() }
        try await Task.sleep(for: .milliseconds(60))
        await store.setFolder(path: second.path)
        await slowScan.value
        #expect(store.folderPath == second.path)
        #expect(store.repositories.map(\.name) == ["fresh-one"])
        #expect(!store.isScanning)
    }

    @Test func debouncedTypingAppliesOnlyTheFinalFolder() async throws {
        let first = try makeFolder(repositories: ["alpha"])
        let final = try makeFolder(repositories: ["omega"])
        defer {
            try? FileManager.default.removeItem(at: first)
            try? FileManager.default.removeItem(at: final)
        }
        let log = RequestLog()
        let store = ProjectsStore(scanner: ProjectScanner(runner: slowRunner(log: log, delay: 0)), folderPath: first.path)
        store.folderDebounce = .milliseconds(80)
        for index in 1...final.path.count {
            store.folderInput = String(final.path.prefix(index))
        }
        #expect(store.folderPath == first.path)
        #expect(await waitUntil { store.repositories.map(\.name) == ["omega"] && !store.isScanning })
        #expect(store.folderPath == final.path)
        #expect(
            Set(log.requests.compactMap(\.workingDirectory).map(GitChangeMatcher.normalized)) == [GitChangeMatcher.normalized(final.path + "/omega")])
    }

    @Test func debounceIgnoresMissingFoldersButSubmitStillApplies() async throws {
        let first = try makeFolder(repositories: ["alpha"])
        defer { try? FileManager.default.removeItem(at: first) }
        let store = ProjectsStore(scanner: ProjectScanner(runner: GitFixtures.healthyRunner()), folderPath: first.path)
        await store.refresh()
        store.folderDebounce = .milliseconds(40)
        store.folderInput = first.path + "/does-not-exi"
        try await Task.sleep(for: .milliseconds(300))
        #expect(store.folderPath == first.path)
        #expect(store.repositories.map(\.name) == ["alpha"])
        #expect(store.folderMessage == nil)
        await store.submitFolder()
        #expect(store.folderPath == first.path + "/does-not-exi")
    }

    @Test func submitAppliesImmediatelyAndReportsToCallback() async throws {
        let first = try makeFolder(repositories: [])
        let second = try makeFolder(repositories: ["beta"])
        defer {
            try? FileManager.default.removeItem(at: first)
            try? FileManager.default.removeItem(at: second)
        }
        let store = ProjectsStore(scanner: ProjectScanner(runner: GitFixtures.healthyRunner()), folderPath: first.path)
        store.folderDebounce = .seconds(30)
        var applied: [String] = []
        store.onFolderApplied = { applied.append($0) }
        store.folderInput = second.path
        await store.submitFolder()
        #expect(store.folderPath == second.path)
        #expect(applied == [second.path])
        #expect(store.repositories.map(\.name) == ["beta"])
    }

    @Test func eventsDuringRescanCoalesceIntoOneMoreRescan() async throws {
        let root = try makeFolder(repositories: ["alpha"])
        defer { try? FileManager.default.removeItem(at: root) }
        let log = RequestLog()
        let store = ProjectsStore(scanner: ProjectScanner(runner: slowRunner(log: log, delay: 0.05)), folderPath: root.path)
        let path = root.appendingPathComponent("alpha").path
        let tasks = (0..<5).map { _ in Task { await store.refreshRepository(at: path) } }
        for task in tasks {
            await task.value
        }
        #expect(log.subcommands.filter { $0 == "status" }.count == 2)
        #expect(store.repositories.map(\.name) == ["alpha"])
    }
}
