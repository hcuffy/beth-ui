import Foundation
import Testing

@testable import BethCore

@MainActor
struct UninstallModelFlowTests {
    private func makeModel(home: UninstallHome, system: FakeUninstallSystem, sessionRunning: Bool) -> UninstallModel {
        UninstallModel(
            dependencies: UninstallDependencies(environment: home.environment, system: system, hasRunningClaudeSession: { sessionRunning }))
    }

    @Test func withoutSessionsTheConfirmationOpensWithEverythingChecked() async {
        let home = UninstallHome()
        let model = makeModel(home: home, system: FakeUninstallSystem(), sessionRunning: false)
        await model.begin()
        #expect(model.phase == .confirming)
        #expect(!model.items.isEmpty)
        #expect(model.selection == Set(model.items.map(\.kind)))
    }

    @Test func runningSessionWarnsFirstAndNoCancels() async {
        let home = UninstallHome()
        let system = FakeUninstallSystem()
        let model = makeModel(home: home, system: system, sessionRunning: true)
        await model.begin()
        #expect(model.phase == .sessionWarning)
        #expect(model.items.isEmpty)
        model.cancel()
        #expect(model.phase == .idle)
        #expect(system.recordedCalls.isEmpty)
    }

    @Test func runningSessionYesContinuesToConfirmation() async {
        let home = UninstallHome()
        let model = makeModel(home: home, system: FakeUninstallSystem(), sessionRunning: true)
        await model.begin()
        model.continueDespiteRunningSession()
        #expect(model.phase == .confirming)
    }

    @Test func cancelInConfirmationRemovesNothing() async throws {
        let home = UninstallHome()
        try home.populate()
        let system = FakeUninstallSystem()
        let model = makeModel(home: home, system: system, sessionRunning: false)
        await model.begin()
        model.cancel()
        #expect(model.phase == .idle)
        #expect(system.recordedCalls.isEmpty)
        #expect(home.exists(home.environment.supportPaths.directory))
    }

    @Test func confirmRunsOnlyTheCheckedItems() async throws {
        let home = UninstallHome()
        try home.populate()
        let system = FakeUninstallSystem()
        let model = makeModel(home: home, system: system, sessionRunning: false)
        await model.begin()
        model.setSelected(.applicationSupport, to: false)
        model.setSelected(.signingCertificate, to: false)
        #expect(!model.isSelected(.applicationSupport))
        await model.confirm()
        guard case .finished(let report) = model.phase else {
            Issue.record("Expected a finished phase")
            return
        }
        #expect(report.failures.isEmpty)
        #expect(home.exists(home.environment.supportPaths.hookScript))
        #expect(!system.recordedCalls.contains("removeSigningCertificate"))
        #expect(system.recordedCalls.last == "moveToTrash:" + home.home + "/Applications/Beth.app")
    }

    @Test func confirmIsIgnoredOutsideTheConfirmation() async {
        let home = UninstallHome()
        let system = FakeUninstallSystem()
        let model = makeModel(home: home, system: system, sessionRunning: false)
        await model.confirm()
        #expect(model.phase == .idle)
        #expect(system.recordedCalls.isEmpty)
    }
}
