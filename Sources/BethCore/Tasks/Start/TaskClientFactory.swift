import Foundation

@MainActor
public struct TaskClientFactory {
    private let secrets: any SecretStore
    private let settings: AppSettings
    private let transport: any TaskHttpTransport
    public var isPollingAllowed: @MainActor @Sendable () -> Bool = { true }
    public var supervisor: FeatureSupervisor?

    public init(secrets: any SecretStore, settings: AppSettings, transport: any TaskHttpTransport = HardenedTaskHttpTransport()) {
        self.secrets = secrets
        self.settings = settings
        self.transport = transport
    }

    public func client(for source: TaskSource) -> (any TaskClient)? {
        guard let token = (try? secrets.readToken(for: source.integration)) ?? nil, !token.isEmpty else { return nil }
        switch source {
        case .linear:
            return LinearClient(token: token, transport: transport)
        case .github:
            let configuration = CodeHostConfiguration(baseUrl: settings.githubBaseUrl, token: token, transport: transport)
            do {
                return try GitHubClient(configuration: configuration)
            } catch {
                return UnavailableTaskClient(source: source, error: error)
            }
        case .gitlab:
            let configuration = CodeHostConfiguration(baseUrl: settings.gitlabBaseUrl, token: token, transport: transport)
            do {
                return try GitLabClient(configuration: configuration)
            } catch {
                return UnavailableTaskClient(source: source, error: error)
            }
        }
    }

    public var dependencies: TasksStoreDependencies {
        var dependencies = TasksStoreDependencies(makeClient: { source in self.isPollingAllowed() ? self.client(for: source) : nil })
        dependencies.supervisor = supervisor
        return dependencies
    }
}
