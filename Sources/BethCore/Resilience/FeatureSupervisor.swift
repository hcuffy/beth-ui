import Foundation
import Observation

public struct SupervisorEnvironment: Sendable {
    public var appVersion: String
    public var osVersion: String
    public var now: @Sendable () -> Date

    public init(
        appVersion: String, osVersion: String = ProcessInfo.processInfo.operatingSystemVersionString,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.appVersion = appVersion
        self.osVersion = osVersion
        self.now = now
    }
}

@MainActor
@Observable
public final class FeatureSupervisor {
    public internal(set) var faults: [FeatureId: FeatureHealth] = [:]
    public private(set) var supervisedFeatures: Set<FeatureId> = []
    @ObservationIgnored let startup: StartupSequence
    @ObservationIgnored let environment: SupervisorEnvironment
    @ObservationIgnored var breakers: [FeatureId: CircuitBreaker] = [:]
    @ObservationIgnored private var resumeHandlers: [FeatureId: [@MainActor () -> Void]] = [:]

    public init(startup: StartupSequence, environment: SupervisorEnvironment) {
        self.startup = startup
        self.environment = environment
    }

    public static func untracked(environment: SupervisorEnvironment = SupervisorEnvironment(appVersion: "")) -> FeatureSupervisor {
        let context = LaunchContext(decision: LaunchVerdict.decide(records: [], crashes: []))
        return FeatureSupervisor(startup: StartupSequence(context: context, session: .untracked), environment: environment)
    }

    public var launchMode: LaunchMode { startup.context.mode }

    public var health: [FeatureId: FeatureHealth] {
        Dictionary(uniqueKeysWithValues: FeatureId.allCases.map { ($0, health(of: $0)) })
    }

    public func health(of feature: FeatureId) -> FeatureHealth {
        guard startup.allows(feature) else {
            return .paused(startup.context.quarantinedFeatures.contains(feature) ? .quarantined(nil) : .safeMode)
        }
        return faults[feature] ?? .running
    }

    public func isAllowed(_ feature: FeatureId) -> Bool {
        switch health(of: feature) {
        case .running, .retrying: true
        case .faulted, .paused: false
        }
    }

    func probeDelay(for feature: FeatureId) -> Duration? {
        guard health(of: feature).isFaulted else { return nil }
        return breakers[feature]?.probeDelay
    }

    public func isProbing(_ feature: FeatureId) -> Bool {
        guard case .retrying = health(of: feature) else { return false }
        return breakers[feature]?.probeDelay != nil
    }

    public func faultReport(for feature: FeatureId) -> ErrorReport? {
        isProbing(feature) ? health(of: feature).report : health(of: feature).faultReport
    }

    func beginProbe(_ feature: FeatureId) {
        guard case .faulted(let report) = faults[feature] else { return }
        faults[feature] = .retrying(report, nextAttemptAt: environment.now())
    }

    public func pause(_ feature: FeatureId, reason: PauseReason) {
        faults[feature] = .paused(reason)
    }

    public func markSupervised(_ feature: FeatureId) {
        supervisedFeatures.insert(feature)
    }

    public var visibleFeatures: [FeatureId] {
        FeatureId.allCases.filter { supervisedFeatures.contains($0) || health(of: $0) != .running }
    }

    public func addResumeHandler(for feature: FeatureId, _ handler: @escaping @MainActor () -> Void) {
        markSupervised(feature)
        resumeHandlers[feature, default: []].append(handler)
    }

    private func runResumeHandlers(for feature: FeatureId) {
        for handler in resumeHandlers[feature] ?? [] { handler() }
    }

    public func resume(_ feature: FeatureId) async {
        clear(feature)
        await startup.resume(feature)
        runResumeHandlers(for: feature)
    }

    public func resumeAll() async {
        let startupPaused = startup.pausedFeatures
        let faulted = faults.keys.filter { !isAllowed($0) }
        for feature in faulted { clear(feature) }
        await startup.resumeAll()
        for feature in Set(startupPaused).union(faulted) { runResumeHandlers(for: feature) }
    }

    public func perform(_ feature: FeatureId, action: @MainActor () async throws -> Void) async {
        if case .paused = health(of: feature) { return }
        do {
            try await action()
            reportSuccess(for: feature)
        } catch is OperationSkipped {
            return
        } catch {
            report(error, for: feature)
        }
    }

    @discardableResult
    public func attempt<Value>(_ feature: FeatureId, action: @MainActor () throws -> Value) -> Value? {
        if case .paused = health(of: feature) { return nil }
        do {
            let value = try action()
            reportSuccess(for: feature)
            return value
        } catch {
            report(error, for: feature)
            return nil
        }
    }

    public func reportSuccess(for feature: FeatureId) {
        if case .faulted = faults[feature] { return }
        if case .paused = faults[feature] { return }
        breakers[feature] = nil
        faults[feature] = nil
    }

    public func clear(_ feature: FeatureId) {
        breakers[feature] = nil
        faults[feature] = nil
    }
}
