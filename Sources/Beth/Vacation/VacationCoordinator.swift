import BethCore
import Foundation

@MainActor
final class VacationCoordinator {
    let store: VacationStore
    let settings: AppSettings

    init(factory: SlackClientFactory, settings: AppSettings) {
        self.settings = settings
        store = VacationStore(settings: settings, dependencies: factory.vacationDependencies)
    }

    func start() {
        store.start()
    }

    func tokenChanged() {
        guard store.isEnabled else { return }
        store.retry()
    }
}
