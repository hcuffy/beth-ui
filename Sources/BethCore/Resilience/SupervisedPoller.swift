public struct PollerConfiguration: Sendable {
    public var feature: FeatureId
    public var interval: @MainActor @Sendable () -> Duration
    public var initialDelay: Duration
    public var sleep: @Sendable (Duration) async throws -> Void

    public init(
        feature: FeatureId, interval: @escaping @MainActor @Sendable () -> Duration, initialDelay: Duration = .zero,
        sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) {
        self.feature = feature
        self.interval = interval
        self.initialDelay = initialDelay
        self.sleep = sleep
    }

    public init(
        feature: FeatureId, interval: Duration, initialDelay: Duration = .zero,
        sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) {
        self.init(feature: feature, interval: { interval }, initialDelay: initialDelay, sleep: sleep)
    }
}

@MainActor
public final class SupervisedPoller {
    private struct Loop {
        let configuration: PollerConfiguration
        let supervisor: FeatureSupervisor
        let operation: @MainActor () async throws -> Void
    }

    private let loop: Loop
    private var task: Task<Void, Never>?
    private var cancelledTask: Task<Void, Never>?
    private var generation = 0
    private var wantsToRun = false

    public init(
        configuration: PollerConfiguration, supervisor: FeatureSupervisor, operation: @escaping @MainActor () async throws -> Void
    ) {
        loop = Loop(configuration: configuration, supervisor: supervisor, operation: operation)
        supervisor.addResumeHandler(for: configuration.feature) { [weak self] in self?.resumeIfWanted() }
    }

    deinit {
        task?.cancel()
    }

    public var isRunning: Bool { task != nil }

    public func start() {
        wantsToRun = true
        guard task == nil else { return }
        generation += 1
        let current = generation
        let loop = loop
        let previous = cancelledTask
        cancelledTask = nil
        task = Task { [weak self] in
            await previous?.value
            guard !Task.isCancelled else { return }
            await Self.run(loop)
            self?.finish(generation: current)
        }
    }

    public func stop() {
        wantsToRun = false
        if let task {
            task.cancel()
            cancelledTask = task
        }
        task = nil
    }

    public func restart() {
        stop()
        start()
    }

    public func startNow() {
        guard loop.supervisor.health(of: loop.configuration.feature) == .running else {
            start()
            return
        }
        restart()
    }

    public func wake() {
        guard !loop.supervisor.health(of: loop.configuration.feature).isFaulted else { return }
        resumeIfWanted()
    }

    private func resumeIfWanted() {
        guard wantsToRun else { return }
        restart()
    }

    private func finish(generation finished: Int) {
        guard finished == generation else { return }
        task = nil
    }

    private static func run(_ loop: Loop) async {
        let feature = loop.configuration.feature
        guard await waitForScheduledRetry(loop) else { return }
        if loop.configuration.initialDelay > .zero {
            guard loop.supervisor.isAllowed(feature) || loop.supervisor.probeDelay(for: feature) != nil else { return }
            guard await sleep(loop.configuration.initialDelay, with: loop.configuration) else { return }
        }
        while !Task.isCancelled {
            if let probeDelay = loop.supervisor.probeDelay(for: feature) {
                guard await sleep(probeDelay, with: loop.configuration) else { return }
                loop.supervisor.beginProbe(feature)
            }
            guard loop.supervisor.isAllowed(feature) else { return }
            let delay: Duration
            do {
                try await loop.operation()
                loop.supervisor.reportSuccess(for: feature)
                delay = loop.configuration.interval()
            } catch is OperationSkipped {
                delay = loop.configuration.interval()
            } catch {
                guard !Task.isCancelled, !(error is CancellationError) else { return }
                guard case .retry(let retryDelay) = loop.supervisor.report(error, for: feature) else { continue }
                delay = retryDelay
            }
            guard await sleep(delay, with: loop.configuration) else { return }
        }
    }

    private static func waitForScheduledRetry(_ loop: Loop) async -> Bool {
        guard case .retrying(_, let nextAttemptAt) = loop.supervisor.health(of: loop.configuration.feature) else { return true }
        let remaining = nextAttemptAt.timeIntervalSince(loop.supervisor.environment.now())
        guard remaining > 0 else { return true }
        return await sleep(.seconds(remaining), with: loop.configuration)
    }

    private static func sleep(_ duration: Duration, with configuration: PollerConfiguration) async -> Bool {
        do {
            try await configuration.sleep(duration)
            return true
        } catch {
            return false
        }
    }
}
