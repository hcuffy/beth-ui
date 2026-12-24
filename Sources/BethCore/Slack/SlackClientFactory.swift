import Foundation

@MainActor
public final class SlackClientFactory {
    private let secrets: any SecretStore
    private let transport: any TaskHttpTransport
    private var cached: SlackClient?
    public var allows: @MainActor @Sendable (FeatureId) -> Bool = { _ in true }
    public var supervisor: FeatureSupervisor?

    public init(secrets: any SecretStore, transport: any TaskHttpTransport = HardenedTaskHttpTransport()) {
        self.secrets = secrets
        self.transport = transport
    }

    public func client() -> (any SlackReading)? {
        slackClient()
    }

    public func directMessaging() -> (any SlackDirectMessaging)? {
        slackClient()
    }

    public func vacationMessaging() -> (any SlackVacationMessaging)? {
        slackClient()
    }

    public var dependencies: SlackStoreDependencies {
        var dependencies = SlackStoreDependencies(makeClient: { self.allows(.slack) ? self.client() : nil })
        dependencies.supervisor = supervisor
        return dependencies
    }

    public var focusDependencies: FocusStoreDependencies {
        var dependencies = FocusStoreDependencies(
            makeClient: { self.allows(.focus) ? self.directMessaging() : nil }, storage: FocusPendingStorage())
        dependencies.supervisor = supervisor
        return dependencies
    }

    public var vacationDependencies: VacationStoreDependencies {
        var dependencies = VacationStoreDependencies(
            makeClient: { self.allows(.vacation) ? self.vacationMessaging() : nil }, storage: VacationStorage())
        dependencies.supervisor = supervisor
        return dependencies
    }

    private func slackClient() -> SlackClient? {
        guard let token = (try? secrets.readToken(for: .slack)) ?? nil, !token.isEmpty else {
            cached = nil
            return nil
        }
        if let cached, cached.token == token { return cached }
        let created = SlackClient(token: token, transport: transport)
        cached = created
        return created
    }
}
