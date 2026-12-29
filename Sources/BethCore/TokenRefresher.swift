import Observation

public enum TokenCheckStatus: Equatable, Sendable {
    case checking
    case connected
    case failed(message: String)
    case paused
}

public struct TokenRefreshTargets {
    public var tasks: TasksStore
    public var slack: SlackStore
    public var focus: FocusStore
    public var vacation: VacationStore

    public init(tasks: TasksStore, slack: SlackStore, focus: FocusStore, vacation: VacationStore) {
        self.tasks = tasks
        self.slack = slack
        self.focus = focus
        self.vacation = vacation
    }
}

@MainActor
@Observable
public final class TokenRefresher {
    private var pending: [Integration: Int] = [:]
    @ObservationIgnored private let targets: TokenRefreshTargets

    public init(targets: TokenRefreshTargets) {
        self.targets = targets
    }

    public func tokenChanged(for integration: Integration) async {
        pending[integration, default: 0] += 1
        defer { pending[integration, default: 1] -= 1 }
        switch integration {
        case .github, .gitlab, .linear:
            await targets.tasks.refreshAfterCredentialChange()
        case .slack:
            await resumeReplies()
            await targets.slack.refreshAfterCredentialChange()
        case .tmetric:
            return
        }
    }

    public func saveBaseUrl(_ text: String, for source: TaskSource, in settings: AppSettings) async -> String? {
        let previous = [settings.githubBaseUrl, settings.gitlabBaseUrl]
        if let problem = settings.saveBaseUrl(text, for: source) { return problem }
        if previous != [settings.githubBaseUrl, settings.gitlabBaseUrl] { await tokenChanged(for: source.integration) }
        return nil
    }

    public func status(for integration: Integration) -> TokenCheckStatus? {
        if pending[integration, default: 0] > 0 { return .checking }
        switch integration {
        case .github, .gitlab, .linear:
            return taskStatus(for: integration)
        case .slack:
            return slackStatus
        case .tmetric:
            return nil
        }
    }

    private func resumeReplies() async {
        if targets.vacation.isEnabled, await resumeUnlessPaused(.vacation, supervisor: targets.vacation.supervisor) {
            targets.vacation.retry()
        }
        if targets.focus.isActive, await resumeUnlessPaused(.focus, supervisor: targets.focus.supervisor) {
            targets.focus.retry()
        }
    }

    private func resumeUnlessPaused(_ feature: FeatureId, supervisor: FeatureSupervisor) async -> Bool {
        if case .paused = supervisor.health(of: feature) { return false }
        if supervisor.health(of: feature).isFaulted { await supervisor.resume(feature) }
        return true
    }

    private func taskStatus(for integration: Integration) -> TokenCheckStatus? {
        if case .paused = targets.tasks.supervisor.health(of: .tasks) { return .paused }
        guard let source = TaskSource(rawValue: integration.rawValue) else { return nil }
        return switch targets.tasks.sourceStates[source] {
        case .loading: .checking
        case .loaded: .connected
        case .failed(let message): .failed(message: message)
        case .notConfigured, nil: nil
        }
    }

    private var slackStatus: TokenCheckStatus? {
        if case .paused = targets.slack.supervisor.health(of: .slack) { return .paused }
        return switch targets.slack.state {
        case .loading: .checking
        case .loaded: .connected
        case .failed(let message): .failed(message: message)
        case .notConfigured: nil
        }
    }
}
