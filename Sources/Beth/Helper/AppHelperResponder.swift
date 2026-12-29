import BethCore
import Foundation

struct HelperAppDependencies {
    let coordinator: AgentCoordinator
    let tasksCoordinator: TasksCoordinator
    let slackCoordinator: SlackCoordinator
    let tmetricStore: TMetricStore
    let projectsStore: ProjectsStore
    let opener: TerminalOpener
    let settings: AppSettings
    let connectionStatus: ConnectionStatus
}

@MainActor
final class AppHelperResponder: HelperResponder {
    let dependencies: HelperAppDependencies

    init(dependencies: HelperAppDependencies) {
        self.dependencies = dependencies
    }

    private var services: ConnectedServices { dependencies.connectionStatus.services }

    func respond(to command: HelperCommand) async -> HelperResponse {
        switch command {
        case .agents: .success(HelperFormatter.agents(dependencies.coordinator.sessionsStore.liveSessions))
        case .tasks: await tasks()
        case .start(let identifier): start(identifier)
        case .jump(let name): jump(name)
        case .timer(let action): await timer(action)
        case .slack: await slack()
        case .open(let project): open(project)
        }
    }

    private func tasks() async -> HelperResponse {
        guard services.hasTaskSource else { return .success([HelperFormatter.noTaskSource]) }
        let store = dependencies.tasksCoordinator.store
        if store.lastRefresh == nil { await store.refreshAfterCredentialChange() }
        return HelperFormatter.taskResponse(store.orderedItems, status: store.listStatus)
    }

    private func start(_ identifier: String) -> HelperResponse {
        guard services.hasTaskSource else { return .failure(HelperFormatter.noTaskSource) }
        guard let item = HelperMatching.task(identifier: identifier, in: dependencies.tasksCoordinator.store.items) else {
            return .failure("No task found for \(identifier).")
        }
        guard item.kind == .issue else { return .failure("\(item.identifier) is not an issue. Only issues can be started.") }
        showWindow()
        dependencies.tasksCoordinator.beginStart(item)
        return .success(["Opened Start task for \(item.identifier) in Beth."])
    }

    private func jump(_ name: String) -> HelperResponse {
        guard let snapshot = HelperMatching.session(named: name, in: dependencies.coordinator.sessionsStore.liveSessions) else {
            return .failure("No live agent matches \(name).")
        }
        dependencies.coordinator.activate(snapshot)
        return .success(["Jumped to \(snapshot.title)."])
    }

    private func slack() async -> HelperResponse {
        guard services.hasSlack else { return .failure("Slack is not connected.") }
        let store = dependencies.slackCoordinator.store
        if store.lastRefresh == nil { await store.refresh() }
        if case .failed(let message) = store.state { return .failure(message) }
        return .success(
            HelperFormatter.slack(
                conversations: store.conversations, mentions: store.unreadMentions, showsPreview: dependencies.settings.slackNotificationPreview))
    }

    private func open(_ project: String) -> HelperResponse {
        guard let repository = HelperMatching.repository(named: project, in: dependencies.projectsStore.repositories) else {
            return .failure("No project matches \(project).")
        }
        showWindow()
        dependencies.opener.open(in: repository.path)
        return .success(["Opened a terminal in \(repository.name)."])
    }

    func showWindow() {
        dependencies.coordinator.openMainWindow?()
        ActivationPolicy.bringToFront()
    }
}
