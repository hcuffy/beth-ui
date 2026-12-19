import Foundation

@MainActor
public final class SlackClientFactory {
    private let secrets: any SecretStore
    private let transport: any TaskHttpTransport
    private var cached: SlackClient?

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

    public var dependencies: SlackStoreDependencies {
        SlackStoreDependencies(makeClient: { self.client() })
    }

    public var focusDependencies: FocusStoreDependencies {
        FocusStoreDependencies(makeClient: { self.directMessaging() }, storage: FocusPendingStorage())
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
