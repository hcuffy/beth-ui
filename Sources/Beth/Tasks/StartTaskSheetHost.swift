import BethCore
import SwiftUI

struct StartTaskServices {
    let projectsStore: ProjectsStore
    let settings: AppSettings
    let tmetricStore: TMetricStore
    let opener: TerminalOpener
}

struct StartTaskSheetHost: View {
    let item: WorkItem
    let coordinator: TasksCoordinator
    let services: StartTaskServices
    @Binding var isRunning: Bool
    let onClose: () -> Void
    @Environment(GitActionsStore.self) private var gitActions
    @State private var model: StartTaskModel?

    var body: some View {
        Group {
            if let model {
                StartTaskSheet(model: model, onClose: onClose)
                    .onChange(of: model.phase == .running, initial: true) { isRunning = model.phase == .running }
                    .onDisappear { isRunning = false }
            }
        }
        .task {
            guard model == nil else { return }
            model = makeModel()
        }
    }

    private func makeModel() -> StartTaskModel {
        let tmetricStore = services.tmetricStore
        let factory = coordinator.factory
        let runner = StartTaskRunnerDependencies(
            git: gitActions.service, queries: gitActions.queries,
            startTimer: { note in await tmetricStore.startTimerOutcome(note: note) },
            markStarted: { plan in await StartTaskMarker.markStarted(plan, client: factory.client(for: plan.item.source)) })
        var startSettings = services.settings.startTaskSettings
        startSettings.hasTimer = tmetricStore.linkedAccount != nil
        let environment = StartTaskEnvironment(repositories: services.projectsStore.repositories, settings: startSettings, runner: runner)
        let created = StartTaskModel(item: item, environment: environment)
        let opener = services.opener
        let settings = services.settings
        created.onLaunch = { launch in
            let isHerdrInstalled = HerdrClient.locate() != nil
            let opensHerdrTab = settings.startTaskOpensHerdrTab && settings.preferences.agents.usesHerdr(isInstalled: isHerdrInstalled)
            guard opensHerdrTab else {
                opener.openClaude(in: launch.directory, modelId: launch.modelId, prompt: launch.prompt)
                return
            }
            Task { await HerdrTabLauncher.open(launch, title: item.identifier, opener: opener) }
        }
        return created
    }
}
