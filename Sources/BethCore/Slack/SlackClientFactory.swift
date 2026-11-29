import Foundation

@MainActor
public struct SlackClientFactory {
    private let secrets: any SecretStore
    private let transport: any TaskHttpTransport

    public init(secrets: any SecretStore, transport: any TaskHttpTransport = HardenedTaskHttpTransport()) {
        self.secrets = secrets
        self.transport = transport
    }

    public func client() -> (any SlackReading)? {
        guard let token = (try? secrets.readToken(for: .slack)) ?? nil, !token.isEmpty else { return nil }
        return SlackClient(token: token, transport: transport)
    }

    public var dependencies: SlackStoreDependencies {
        SlackStoreDependencies(makeClient: { self.client() })
    }
}
