import Foundation

public enum McpOAuthConstants {
    public static let redirectUri = "beth://oauth/callback"
    public static let callbackScheme = "beth"
    public static let clientName = "Beth"
    public static let responseLimit = 64 * 1024
    public static let refreshMargin: TimeInterval = 60
    public static let minimumLifetime: TimeInterval = 30
    public static let maximumLifetime: TimeInterval = 365 * 24 * 3600
}

public struct McpAuthChallenge: Equatable, Sendable {
    public var resourceMetadata: URL?
    public var scope: String?

    public init(resourceMetadata: URL? = nil, scope: String? = nil) {
        self.resourceMetadata = resourceMetadata
        self.scope = scope
    }
}

public enum McpAuthError: Error, Equatable, Sendable {
    case needsLogin
    case cancelled
    case insecureUrl(String)
    case discoveryFailed(String)
    case issuerMismatch
    case pkceUnsupported
    case responseTooLarge
    case registrationUnsupported
    case registrationFailed(String)
    case authorizationDenied(String)
    case invalidCallback(String)
    case stateMismatch
    case tokenRequestFailed(String)
    case invalidGrant
    case unsupportedTokenType
    case transport(String)
    case storage(String)
    case randomFailed

    public var message: String {
        switch self {
        case .needsLogin: "This server needs a login."
        case .cancelled: "The login was cancelled."
        case .insecureUrl(let name): "The login server sent an address that is not allowed (\(name)). Use https."
        case .discoveryFailed(let reason): "Could not find the login server: \(reason)"
        case .issuerMismatch: "The login server's metadata names a different issuer."
        case .pkceUnsupported: "The login server does not support PKCE with S256."
        case .responseTooLarge: "The login server's response is larger than 64 KB."
        case .registrationUnsupported: "This server needs a client ID Beth cannot register; not supported yet."
        case .registrationFailed(let reason): "The login server refused the registration: \(reason)"
        case .authorizationDenied(let reason): "The login was not completed: \(reason)"
        case .invalidCallback(let reason): "The login answer is not valid: \(reason)"
        case .stateMismatch: "The login answer does not belong to this login."
        case .tokenRequestFailed(let reason): "The login server refused the token request: \(reason)"
        case .invalidGrant: "The login is no longer valid."
        case .unsupportedTokenType: "The login server returned a token type Beth does not support."
        case .transport(let reason): reason
        case .storage(let reason): "Could not use the Keychain: \(reason)"
        case .randomFailed: "Could not create random bytes."
        }
    }
}

public protocol McpAuthHttp: Sendable {
    func send(_ request: URLRequest) async throws(McpAuthError) -> McpAuthResponse
}

public struct McpAuthResponse: Sendable {
    public var status: Int
    public var body: Data

    public init(status: Int, body: Data) {
        self.status = status
        self.body = body
    }
}

public protocol McpWebAuthPresenting: Sendable {
    func authenticate(url: URL, callbackScheme: String) async throws -> URL
}

public protocol McpAccessTokenSource: Sendable {
    func accessToken() async throws -> String?
    func storedAccessToken() async -> String?
    func refreshedAccessToken(rejecting token: String) async throws -> String
}

extension McpAccessTokenSource {
    public func storedAccessToken() async -> String? { nil }
}

public struct McpOAuthRecord: Codable, Equatable, Sendable, CustomStringConvertible, CustomDebugStringConvertible {
    public var clientId: String
    public var clientSecret: String?
    public var tokenEndpoint: String
    public var issuer: String?
    public var accessToken: String
    public var refreshToken: String?
    public var expiresAt: Date?
    public var resource: String
    public var lifetime: TimeInterval?

    public init(
        clientId: String, clientSecret: String?, tokenEndpoint: String, issuer: String?, accessToken: String,
        refreshToken: String?, expiresAt: Date?, resource: String, lifetime: TimeInterval? = nil
    ) {
        self.clientId = clientId
        self.clientSecret = clientSecret
        self.tokenEndpoint = tokenEndpoint
        self.issuer = issuer
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.expiresAt = expiresAt
        self.resource = resource
        self.lifetime = lifetime
    }

    public var description: String { "McpOAuthRecord(resource: \(resource))" }
    public var debugDescription: String { description }

    func isUsable(at date: Date) -> Bool {
        guard let expiresAt else { return true }
        let margin = min(McpOAuthConstants.refreshMargin, (lifetime ?? 2 * McpOAuthConstants.refreshMargin) / 2)
        return expiresAt.timeIntervalSince(date) > margin
    }
}

public struct McpOAuthRecordStore: Sendable {
    private let secretStore: any SecretStore

    public init(secretStore: any SecretStore) {
        self.secretStore = secretStore
    }

    public func hasRecord(for accountId: UUID) -> Bool {
        secretStore.hasSecret(account: CustomAccountKeys.oauth(for: accountId))
    }

    public func load(for accountId: UUID) throws(McpAuthError) -> McpOAuthRecord? {
        let text: String?
        do { text = try secretStore.readSecret(account: CustomAccountKeys.oauth(for: accountId)) } catch { throw .storage("\(error)") }
        guard let text, let record = try? JSONDecoder().decode(McpOAuthRecord.self, from: Data(text.utf8)) else { return nil }
        return record
    }

    public func save(_ record: McpOAuthRecord, for accountId: UUID) throws(McpAuthError) {
        guard let data = try? JSONEncoder().encode(record) else { throw .storage("encoding failed") }
        do { try secretStore.saveSecret(String(decoding: data, as: UTF8.self), account: CustomAccountKeys.oauth(for: accountId)) } catch {
            throw .storage("\(error)")
        }
    }

    public func delete(for accountId: UUID) throws(McpAuthError) {
        do { try secretStore.deleteSecret(account: CustomAccountKeys.oauth(for: accountId)) } catch { throw .storage("\(error)") }
    }
}

enum McpAuthText {
    static func singleLine(_ text: String, limit: Int = 200) -> String {
        let flat = ControlCharacterSanitizer.singleLine(text).trimmingCharacters(in: .whitespaces)
        return flat.count > limit ? String(flat.prefix(limit)) : flat
    }
}
