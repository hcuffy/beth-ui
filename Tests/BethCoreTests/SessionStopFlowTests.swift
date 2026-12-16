import BethCore
import Foundation
import Testing

@testable import BethCore

@MainActor
struct SessionStopFlowTests {
    private struct Setup {
        let store: SessionsStore
        let flow: SessionStopFlow
        let signaler: FakeSignaler
        let table: FakeProcessTable
    }

    private func makeSetup(diesOn: Set<ProcessSignal> = [.terminate]) async throws -> Setup {
        let home = SessionFixtures.makeTemporaryDirectory()
        let paths = BethSupportPaths(directory: home + "/support")
        let directory = "\(home)/.claude/projects/a"
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        SessionSearchFixtures.write([SessionFixtures.user("Task", cwd: "/work/alpha")], to: "\(directory)/\(SessionFixtures.firstId).jsonl")
        let table = FakeProcessTable([StopFixtures.process(resumed: SessionFixtures.firstId)])
        let signaler = FakeSignaler(table: table, diesOn: diesOn)
        let stopper = SessionStopper(
            lookup: table, signaler: signaler,
            timing: SessionStopTiming(gracePeriod: .seconds(1), forcePeriod: .seconds(1), pollInterval: .milliseconds(250)),
            sleep: { _ in })
        let sources = SessionSources(
            indexer: SessionIndexer(discovery: SessionDiscovery(homeDirectory: home)),
            hookReader: HookEventReader(paths: paths),
            paths: paths,
            processDetector: OpenSessionDetector(
                runner: FakeCommandRunner { _ in CommandResult(standardOutput: "") }, defaultConfigPath: home + "/.claude"),
            herdr: nil
        )
        let store = SessionsStore(sources: sources, stopper: stopper)
        try FileManager.default.createDirectory(atPath: home + "/support", withIntermediateDirectories: true)
        let stamp = Int(Date().timeIntervalSince1970) + 10
        FileManager.default.createFile(
            atPath: paths.events, contents: Data("\(stamp)\tNotification\t\(SessionFixtures.firstId)\tpermission_prompt\t\n".utf8))
        await store.refreshAll()
        return Setup(store: store, flow: SessionStopFlow(store: store), signaler: signaler, table: table)
    }

    @Test func declinedConfirmationSendsNoSignal() async throws {
        let setup = try await makeSetup()
        let snapshot = try #require(setup.store.liveSessions.first)
        setup.flow.request(snapshot)
        #expect(setup.flow.pending?.id == snapshot.id)
        setup.flow.cancel()
        #expect(setup.flow.pending == nil)
        #expect(setup.signaler.sent.isEmpty)
        #expect(setup.store.liveSessions.count == 1)
    }

    @Test func confirmedStopEndsTheProcessAndMarksTheSessionNotRunning() async throws {
        let setup = try await makeSetup()
        let snapshot = try #require(setup.store.liveSessions.first)
        setup.flow.request(snapshot)
        await setup.flow.confirm(snapshot)
        #expect(setup.signaler.sent == ["terminate-100"])
        #expect(setup.flow.failureMessage == nil)
        #expect(setup.store.liveSessions.isEmpty)
        #expect(setup.store.snapshot(id: snapshot.id)?.isLive == false)
        #expect(FileManager.default.fileExists(atPath: snapshot.session.path))
    }

    @Test func failureShowsAMessageAndKeepsTheSessionRunning() async throws {
        let setup = try await makeSetup(diesOn: [])
        let snapshot = try #require(setup.store.liveSessions.first)
        await setup.flow.confirm(snapshot)
        #expect(setup.flow.failureMessage == "The session did not exit.")
        #expect(setup.store.liveSessions.count == 1)
    }

    @Test func sessionWithoutAProcessCannotBeStopped() async throws {
        let setup = try await makeSetup()
        let snapshot = try #require(setup.store.liveSessions.first)
        setup.table.remove(pid: 100)
        await setup.flow.confirm(snapshot)
        #expect(setup.flow.failureMessage == StopUnavailableReason.processNotFound.message)
        #expect(setup.signaler.sent.isEmpty)
    }

    @Test func notRunningSessionHasNoStop() async throws {
        let setup = try await makeSetup()
        let snapshot = try #require(setup.store.liveSessions.first)
        let idle = SessionSnapshot(session: snapshot.session, status: .idle, isLive: false, paneId: nil)
        #expect(setup.flow.availability(for: idle) == .unavailable("This session is not running."))
        setup.flow.request(idle)
        #expect(setup.flow.pending == nil)
    }

    @Test func confirmationNamesTheSessionAndProject() throws {
        let snapshot = SessionSearchFixtures.snapshot(
            lines: [SessionFixtures.user("Refactor login")], directory: SessionFixtures.makeTemporaryDirectory())
        #expect(SessionStopFlow.confirmationTitle(for: snapshot) == "Stop “Refactor login”?")
        #expect(SessionStopFlow.confirmationMessage(for: snapshot).contains("in alpha"))
    }
}
