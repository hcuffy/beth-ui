import Observation

public struct StartupStep {
    public let feature: FeatureId
    public let start: @MainActor () async -> Void

    public init(feature: FeatureId, start: @escaping @MainActor () async -> Void) {
        self.feature = feature
        self.start = start
    }
}

@MainActor
@Observable
public final class StartupSequence {
    public private(set) var context: LaunchContext
    private var resumedFeatures: Set<FeatureId> = []
    @ObservationIgnored private var startedFeatures: Set<FeatureId> = []
    @ObservationIgnored private var steps: [StartupStep] = []
    @ObservationIgnored private var hasRun = false
    @ObservationIgnored private let session: LaunchSession

    public init(context: LaunchContext, session: LaunchSession) {
        self.context = context
        self.session = session
    }

    public func allows(_ feature: FeatureId) -> Bool {
        resumedFeatures.contains(feature) || context.allows(feature)
    }

    public var pausedFeatures: [FeatureId] {
        FeatureId.allCases.filter { feature in !allows(feature) && steps.contains { $0.feature == feature } }
    }

    public var needsBanner: Bool { context.didResetFail || !pausedFeatures.isEmpty }

    public func dismissResetFailure() {
        context.didResetFail = false
    }

    @discardableResult
    public func run(_ steps: [StartupStep]) async -> Bool {
        guard !hasRun else { return false }
        hasRun = true
        self.steps = steps
        for step in steps where allows(step.feature) {
            await start(step)
        }
        return true
    }

    public func resume(_ feature: FeatureId) async {
        guard !allows(feature) else { return }
        resumedFeatures.insert(feature)
        for step in steps where step.feature == feature {
            await start(step)
        }
    }

    public func resumeAll() async {
        let paused = pausedFeatures
        resumedFeatures.formUnion(paused)
        for step in steps where paused.contains(step.feature) {
            await start(step)
        }
    }

    private func start(_ step: StartupStep) async {
        guard startedFeatures.insert(step.feature).inserted else { return }
        session.enter(step.feature)
        await step.start()
        session.leave()
    }
}
