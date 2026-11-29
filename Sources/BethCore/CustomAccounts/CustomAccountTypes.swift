import Foundation

public enum CustomAuthStyle: Codable, Equatable, Sendable {
    case bearer
    case header(name: String)

    public var headerName: String {
        switch self {
        case .bearer: "Authorization"
        case .header(let name): name
        }
    }

    public func headerValue(token: String) -> String {
        switch self {
        case .bearer: "Bearer \(token)"
        case .header: token
        }
    }
}

public enum CustomEntryValue: Codable, Equatable, Sendable {
    case plain(value: String)
    case secret(reference: String)
}

public enum CustomArgument: Codable, Equatable, Sendable {
    case plain(String)
    case secret(reference: String)

    private enum CodingKeys: String, CodingKey {
        case secret
    }

    public init(from decoder: any Decoder) throws {
        if let single = try? decoder.singleValueContainer(), let text = try? single.decode(String.self) {
            self = .plain(text)
            return
        }
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self = .secret(reference: try container.decode(String.self, forKey: .secret))
    }

    public func encode(to encoder: any Encoder) throws {
        switch self {
        case .plain(let text):
            var container = encoder.singleValueContainer()
            try container.encode(text)
        case .secret(let reference):
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(reference, forKey: .secret)
        }
    }

    public static func plainList(_ values: [String]) -> [CustomArgument] {
        values.map { .plain($0) }
    }
}

public struct CustomEntry: Codable, Equatable, Sendable {
    public var name: String
    public var value: CustomEntryValue

    public init(name: String, value: CustomEntryValue) {
        self.name = name
        self.value = value
    }
}

public struct CustomServiceConfig: Codable, Equatable, Sendable {
    public var baseUrl: String
    public var authStyle: CustomAuthStyle
    public var tokenReference: String

    public init(baseUrl: String, authStyle: CustomAuthStyle, tokenReference: String) {
        self.baseUrl = baseUrl
        self.authStyle = authStyle
        self.tokenReference = tokenReference
    }
}

public enum McpTransportConfig: Codable, Equatable, Sendable {
    case stdio(command: String, arguments: [CustomArgument], environment: [CustomEntry])
    case http(url: String, headers: [CustomEntry])
}

public struct CustomMcpConfig: Codable, Equatable, Sendable {
    public var isEnabled: Bool
    public var transport: McpTransportConfig

    public init(isEnabled: Bool, transport: McpTransportConfig) {
        self.isEnabled = isEnabled
        self.transport = transport
    }
}

public enum CustomAccountKind: Codable, Equatable, Sendable {
    case service(CustomServiceConfig)
    case mcp(CustomMcpConfig)
}

public struct CustomAccount: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var kind: CustomAccountKind

    public init(id: UUID, name: String, kind: CustomAccountKind) {
        self.id = id
        self.name = name
        self.kind = kind
    }

    public var kindLabel: String {
        switch kind {
        case .service: "Service"
        case .mcp(let config):
            switch config.transport {
            case .stdio: "MCP stdio"
            case .http: "MCP HTTP"
            }
        }
    }

    public var secretReferences: [String] {
        switch kind {
        case .service(let config):
            return [config.tokenReference]
        case .mcp(let config):
            var references: [String] = []
            let entries: [CustomEntry]
            switch config.transport {
            case .stdio(_, let arguments, let environment):
                entries = environment
                references = arguments.compactMap { argument in
                    guard case .secret(let reference) = argument else { return nil }
                    return reference
                }
            case .http(_, let headers): entries = headers
            }
            return references
                + entries.compactMap { entry in
                    guard case .secret(let reference) = entry.value else { return nil }
                    return reference
                }
        }
    }
}

public enum CustomAccountKeys {
    public static func token(for id: UUID) -> String {
        "custom.\(id.uuidString.lowercased()).token"
    }

    public static func oauth(for id: UUID) -> String {
        "custom.\(id.uuidString.lowercased()).oauth"
    }

    public static func entry(for id: UUID, scope: String, name: String) -> String {
        "custom.\(id.uuidString.lowercased()).\(scope).\(name)"
    }
}

public struct CustomAccountSubmission: Equatable, Sendable {
    public var account: CustomAccount
    public var secrets: [String: String]

    public init(account: CustomAccount, secrets: [String: String]) {
        self.account = account
        self.secrets = secrets
    }
}

public struct CustomTestResult: Equatable, Sendable {
    public var date: Date
    public var isSuccess: Bool
    public var summary: String
    public var detail: String?

    public init(date: Date = Date(), isSuccess: Bool, summary: String, detail: String? = nil) {
        self.date = date
        self.isSuccess = isSuccess
        self.summary = summary
        self.detail = detail
    }
}

public enum CustomAccountsError: Error, Equatable, Sendable {
    case unreadableFile
    case unsupportedVersion(Int)
    case writeFailed(String)
    case secretFailed(String)
    case blockedByUnreadableFile
    case secretInPlainText(account: String, field: String)
}
