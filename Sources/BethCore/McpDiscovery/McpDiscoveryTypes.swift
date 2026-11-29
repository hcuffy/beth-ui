import Foundation

public enum DiscoveryScope: String, Equatable, Hashable, Sendable {
    case user
    case project
}

public struct DiscoverySource: Equatable, Hashable, Sendable {
    public var label: String
    public var scope: DiscoveryScope
    public var path: String

    public init(label: String, scope: DiscoveryScope, path: String) {
        self.label = label
        self.scope = scope
        self.path = path
    }
}

public enum McpSecretClassifier {
    public static let maskedPreview = "••••••••"

    public static func isSecret(name: String) -> Bool {
        SecretDetector.isSecretLikeName(name)
    }
}

public struct DiscoveredValue: Equatable, Sendable {
    public var name: String
    public var value: String
    public var isSecret: Bool

    public init(name: String, value: String) {
        self.name = name
        self.value = value
        isSecret = CustomSecretPolicy.isSecret(name: name, value: value)
    }

    public var preview: String { isSecret ? McpSecretClassifier.maskedPreview : value }
}

public enum DiscoveredTransport: Equatable, Sendable {
    case stdio(command: String, arguments: [String], environment: [DiscoveredValue])
    case http(url: String, headers: [DiscoveredValue])

    public var badge: String {
        switch self {
        case .stdio: "stdio"
        case .http: "HTTP"
        }
    }

    public var summaryLine: String {
        switch self {
        case .stdio(let command, let arguments, _): McpCommandLine.display(command: command, arguments: maskedArguments(arguments))
        case .http(let url, _): SecretDetector.isSecretLikeValue(url) ? McpSecretClassifier.maskedPreview : url
        }
    }

    private func maskedArguments(_ arguments: [String]) -> [CustomArgument] {
        let indices = CustomSecretPolicy.secretArgumentIndices(arguments)
        return arguments.enumerated().map { index, text in
            indices.contains(index) ? .secret(reference: "") : .plain(text)
        }
    }

    public var values: [DiscoveredValue] {
        switch self {
        case .stdio(_, _, let environment): environment
        case .http(_, let headers): headers
        }
    }

    static let secretMarker = "\u{0}secret"

    var storedIdentity: String {
        guard case .stdio(let command, let arguments, _) = self else { return identity }
        let indices = CustomSecretPolicy.secretArgumentIndices(arguments)
        let marked = arguments.enumerated().map { indices.contains($0.offset) ? Self.secretMarker : $0.element }
        return (["stdio", command] + marked).joined(separator: "\u{1F}")
    }

    public var identity: String {
        switch self {
        case .stdio(let command, let arguments, _): (["stdio", command] + arguments).joined(separator: "\u{1F}")
        case .http(let url, _): "http\u{1F}" + url
        }
    }
}

public struct DiscoveredMcpServer: Identifiable, Equatable, Sendable {
    public var name: String
    public var transport: DiscoveredTransport
    public var sources: [DiscoverySource]
    public var isAlreadyAdded = false

    public init(name: String, transport: DiscoveredTransport, sources: [DiscoverySource]) {
        self.name = name
        self.transport = transport
        self.sources = sources
    }

    public var id: String { name + "\u{1E}" + transport.identity }

    public var primarySource: DiscoverySource? { sources.first }
}
