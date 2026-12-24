import Foundation
import Testing

@testable import BethCore

@MainActor
private final class Recorder {
    var started: [FeatureId] = []

    func steps(_ features: [FeatureId]) -> [StartupStep] {
        features.map { feature in StartupStep(feature: feature) { self.started.append(feature) } }
    }
}

@MainActor
struct StartupSequencePausedStepTests {
    private let directory = FileManager.default.temporaryDirectory.appendingPathComponent("beth-startup-\(UUID().uuidString)")
    private var journal: LaunchJournal { LaunchJournal(url: directory.appendingPathComponent("launch-journal.json")) }

    private func sequence(failedStarts: Int, during feature: FeatureId? = nil) -> StartupSequence {
        let record = LaunchRecord(startedAt: Date(timeIntervalSince1970: 0), appVersion: "1.0.0", phase: .starting(feature))
        let decision = LaunchVerdict.decide(records: Array(repeating: record, count: failedStarts), crashes: [])
        let environment = LaunchEnvironment(appVersion: "1.0.0", isOnlyCopy: true, legacyMarkerPath: directory.path + "/running")
        let session = LaunchSession.begin(journal: journal, environment: environment).session
        return StartupSequence(context: LaunchContext(decision: decision), session: session)
    }

    @Test func aHealthyStartRunsEveryStepInOrderOnlyOnce() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let recorder = Recorder()
        let startup = sequence(failedStarts: 0)

        let first = await startup.run(recorder.steps([.updates, .slack, .projects]))
        let second = await startup.run(recorder.steps([.updates]))

        #expect(first && !second)
        #expect(recorder.started == [.updates, .slack, .projects])
        #expect(!startup.needsBanner)
        #expect(try journal.load().last?.phase == .starting(nil))
    }

    @Test func aCrashAfterStartupBlamesNoFeatureButACrashInsideAStepDoes() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let startup = sequence(failedStarts: 0)
        var during: Set<FeatureId> = []

        await startup.run([
            StartupStep(feature: .mcpServers) {
                during = LaunchVerdict.decide(records: (try? self.journal.load()) ?? [], crashes: []).quarantinedFeatures
            }
        ])
        let after = LaunchVerdict.decide(records: try journal.load(), crashes: [])

        #expect(during == [.mcpServers])
        #expect(after.quarantinedFeatures.isEmpty)
        #expect(after.uncleanStreak == 1)
    }

    @Test func aQuarantinedStepIsSkippedAndLeavesNoBreadcrumb() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let recorder = Recorder()
        let startup = sequence(failedStarts: 1, during: .slack)

        await startup.run(recorder.steps([.updates, .slack]))

        #expect(recorder.started == [.updates])
        #expect(startup.pausedFeatures == [.slack])
        #expect(try journal.load().last?.phase == .starting(nil))
    }

    @Test func safeModeSkipsPausedStepsUntilOneIsResumed() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let recorder = Recorder()
        let startup = sequence(failedStarts: 2)
        await startup.run(recorder.steps([.updates, .slack, .tasks, .sessions]))
        #expect(recorder.started == [.updates, .sessions])
        #expect(startup.pausedFeatures == [.slack, .tasks])

        await startup.resume(.tasks)
        await startup.resume(.tasks)

        #expect(recorder.started == [.updates, .sessions, .tasks])
        #expect(startup.pausedFeatures == [.slack])
        #expect(startup.allows(.tasks))
        #expect(try journal.load().last?.phase == .starting(nil))
    }

    @Test func resumeAllStartsEverythingThatWasPaused() async {
        defer { try? FileManager.default.removeItem(at: directory) }
        let recorder = Recorder()
        let startup = sequence(failedStarts: 4, during: .slack)
        await startup.run(recorder.steps([.updates, .slack, .tasks]))

        await startup.resumeAll()

        #expect(recorder.started == [.updates, .slack, .tasks])
        #expect(startup.pausedFeatures.isEmpty)
        #expect(!startup.needsBanner)
    }
}
