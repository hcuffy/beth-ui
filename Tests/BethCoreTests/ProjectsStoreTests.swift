import Foundation
import Synchronization
import Testing

@testable import BethCore

@MainActor
struct ProjectsStoreTests {
    private func repository(_ name: String, branch: String) -> GitRepository {
        GitRepository(
            path: "/work/\(name)",
            status: GitStatusSummary(branchName: branch, isDetached: false, changedFileCount: 0),
            listings: GitRepositoryListings(branches: [], worktrees: [])
        )
    }

    @Test func searchMatchesNameAndBranchCaseInsensitively() {
        let repositories = [repository("alpha-service", branch: "main"), repository("beta-app", branch: "feature/Search")]
        #expect(ProjectsStore.filter(repositories, matching: "ALPHA").map(\.name) == ["alpha-service"])
        #expect(ProjectsStore.filter(repositories, matching: "search").map(\.name) == ["beta-app"])
        #expect(ProjectsStore.filter(repositories, matching: "  ").count == 2)
        #expect(ProjectsStore.filter(repositories, matching: "zzz").isEmpty)
    }

    @Test func aBurstOfChangesUsesAFewWorkersAndReadsEachPathOnce() async throws {
        let reads = Mutex<[String]>([])
        let runner = FakeCommandRunner { request in
            if request.arguments.contains("status") { reads.withLock { $0.append(request.workingDirectory ?? "") } }
            return CommandResult(standardOutput: "", standardError: "", exitCode: 0)
        }
        let store = ProjectsStore(scanner: ProjectScanner(runner: runner), folderPath: "/work")
        let paths = Set((1...20).map { "/work/repository-\($0)" })
        store.handleChanges(paths)
        store.handleChanges(paths)
        #expect(store.changeWorkerCount == ProjectsStore.changeWorkerLimit)
        #expect(store.changedPaths.count == 20)
        #expect(await eventually { store.changeWorkerCount == 0 })
        #expect(reads.withLock { $0.count } == 20)
    }

    @Test func aNewPathDoesNotWaitForABusyWorker() async {
        let runner = GatedStatusRunner()
        let store = ProjectsStore(scanner: ProjectScanner(runner: runner), folderPath: "/work")
        store.handleChanges(["/work/slow"])
        #expect(await eventually { runner.reads == ["/work/slow"] })
        store.handleChanges(["/work/fast"])
        #expect(await eventually { runner.reads.contains("/work/fast") })
        runner.release()
        #expect(await eventually { store.changeWorkerCount == 0 })
    }

    @Test func stoppingTheWatcherDropsQueuedPaths() async {
        let runner = GatedStatusRunner()
        let store = ProjectsStore(scanner: ProjectScanner(runner: runner), folderPath: "/work")
        store.handleChanges(Set((1...20).map { "/work/repository-\($0)" }))
        store.stopWatching()
        #expect(store.changedPaths.isEmpty)
        #expect(await eventually { store.changeWorkerCount == 0 })
        #expect(runner.reads.isEmpty)
    }

    @Test func refreshIfStaleThrottlesToThirtySeconds() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("beth-store-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root.appendingPathComponent("alpha-service/.git"), withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let clock = ClockBox()
        let store = ProjectsStore(scanner: ProjectScanner(runner: GitFixtures.healthyRunner()), folderPath: root.path) { clock.current }
        await store.refresh()
        #expect(store.repositories.count == 1)
        try FileManager.default.createDirectory(at: root.appendingPathComponent("beta-app/.git"), withIntermediateDirectories: true)
        clock.advance(by: 10)
        await store.refreshIfStale()
        #expect(store.repositories.count == 1)
        clock.advance(by: 25)
        await store.refreshIfStale()
        #expect(store.repositories.count == 2)
    }
}

private final class GatedStatusRunner: CommandRunner {
    private let recorded = Mutex<[String]>([])
    private let isReleased = Mutex(false)

    var reads: [String] { recorded.withLock { $0 } }

    func release() { isReleased.withLock { $0 = true } }

    func run(_ request: CommandRequest) async throws -> CommandResult {
        let path = request.workingDirectory ?? ""
        if request.arguments.contains("status") {
            recorded.withLock { $0.append(path) }
            while path.hasSuffix("slow"), !isReleased.withLock({ $0 }) { try await Task.sleep(for: .milliseconds(5)) }
        }
        return CommandResult(standardOutput: "", standardError: "", exitCode: 0)
    }
}

final class ClockBox: @unchecked Sendable {
    private let lock = NSLock()
    private var date = Date(timeIntervalSince1970: 1_000_000)

    var current: Date { lock.withLock { date } }

    func advance(by seconds: TimeInterval) {
        lock.withLock { date = date.addingTimeInterval(seconds) }
    }
}
