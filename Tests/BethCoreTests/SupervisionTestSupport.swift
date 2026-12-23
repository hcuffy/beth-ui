import Foundation
import Synchronization

@testable import BethCore

let supervisionClock = Date(timeIntervalSince1970: 1_700_000_000)

struct SupervisionTestError: ClassifiedError, Equatable {
    var failureKind: FailureKind
    var message: String

    static let transient = SupervisionTestError(failureKind: .transient, message: "Temporary problem.")
    static let permanent = SupervisionTestError(failureKind: .permanent, message: "Permanent problem.")

    static func rateLimited(seconds: Int?) -> SupervisionTestError {
        SupervisionTestError(failureKind: .rateLimited(seconds: seconds), message: "Slow down.")
    }
}

@MainActor
func makeSupervisor(failedStarts: Int = 0, during feature: FeatureId? = nil, isSafeModeRequested: Bool = false) -> FeatureSupervisor {
    let record = LaunchRecord(startedAt: Date(timeIntervalSince1970: 0), appVersion: "1.0.0", phase: .starting(feature))
    let decision = LaunchVerdict.decide(records: Array(repeating: record, count: failedStarts), crashes: [])
    let context = LaunchContext(decision: decision, isSafeModeRequested: isSafeModeRequested)
    let startup = StartupSequence(context: context, session: .untracked)
    let environment = SupervisorEnvironment(appVersion: "1.0.0", osVersion: "26.0", now: { supervisionClock })
    return FeatureSupervisor(startup: startup, environment: environment)
}

@MainActor
func eventually(_ condition: @MainActor () -> Bool) async -> Bool {
    for _ in 0..<2000 {
        if condition() { return true }
        await Task.yield()
    }
    return condition()
}

@MainActor
func settle() async {
    for _ in 0..<50 { await Task.yield() }
}

@MainActor
final class ScriptedOperation {
    private var results: [Result<Void, Error>]
    private(set) var callCount = 0

    init(_ results: [Result<Void, Error>]) {
        self.results = results
    }

    func replace(with newResults: [Result<Void, Error>]) {
        results = newResults
    }

    func run() async throws {
        callCount += 1
        let index = min(callCount, results.count) - 1
        try results[index].get()
    }
}

final class FakeSleeper: Sendable {
    private struct State {
        var durations: [Duration] = []
        var credits = 0
        var waiters: [UUID: CheckedContinuation<Result<Void, any Error>, Never>] = [:]
        var cancelled: Set<UUID> = []
    }

    private let state = Mutex(State())

    var durations: [Duration] { state.withLock { $0.durations } }

    func sleep(_ duration: Duration) async throws {
        let id = UUID()
        state.withLock { $0.durations.append(duration) }
        try await withTaskCancellationHandler {
            try await withCheckedResultContinuation { (continuation: CheckedContinuation<Result<Void, any Error>, Never>) in
                let outcome: Result<Void, any Error>? = state.withLock { state in
                    if state.cancelled.remove(id) != nil { return .failure(CancellationError()) }
                    if state.credits > 0 {
                        state.credits -= 1
                        return .success(())
                    }
                    state.waiters[id] = continuation
                    return nil
                }
                if let outcome { continuation.resume(returning: outcome) }
            }
        } onCancel: {
            let waiter = state.withLock { state -> CheckedContinuation<Result<Void, any Error>, Never>? in
                if let waiter = state.waiters.removeValue(forKey: id) { return waiter }
                state.cancelled.insert(id)
                return nil
            }
            waiter?.resume(returning: .failure(CancellationError()))
        }
    }

    func wake() {
        let waiter = state.withLock { state -> CheckedContinuation<Result<Void, any Error>, Never>? in
            guard let first = state.waiters.first else {
                state.credits += 1
                return nil
            }
            state.waiters.removeValue(forKey: first.key)
            return first.value
        }
        waiter?.resume(returning: .success(()))
    }
}
