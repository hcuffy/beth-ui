import BethCore
import Foundation

@MainActor
final class InsightScheduleCoordinator {
    static let interval: Duration = .seconds(3600)

    private let store: InsightStore
    private var task: Task<Void, Never>?

    init(store: InsightStore) {
        self.store = store
    }

    func start() {
        guard task == nil else { return }
        task = Task { [weak self] in
            while !Task.isCancelled {
                guard await self?.tick() != nil else { return }
                try? await Task.sleep(for: Self.interval)
            }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
    }

    private func tick() async -> Bool {
        guard store.isEnabled else { return true }
        await store.scanIfDue()
        return true
    }
}
