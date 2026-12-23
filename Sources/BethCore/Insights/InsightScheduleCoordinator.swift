import Foundation

@MainActor
public final class InsightScheduleCoordinator {
    public static let interval: Duration = .seconds(3600)

    private let poller: SupervisedPoller

    public init(
        store: InsightStore, supervisor: FeatureSupervisor,
        sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) {
        poller = SupervisedPoller(
            configuration: PollerConfiguration(feature: .insights, interval: Self.interval, sleep: sleep), supervisor: supervisor
        ) { [weak store] in
            guard let store, store.isEnabled else { return }
            await store.scanIfDue()
        }
    }

    public func start() {
        poller.start()
    }

    public func stop() {
        poller.stop()
    }
}
