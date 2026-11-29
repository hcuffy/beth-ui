import Foundation
import Security

public enum ConnectorTokenError: Error, Equatable, Sendable {
    case randomFailed
    case storageFailed
}

public enum ConnectorRandom {
    public static func base64Url(byteCount: Int) throws(ConnectorTokenError) -> String {
        var bytes = [UInt8](repeating: 0, count: byteCount)
        guard SecRandomCopyBytes(kSecRandomDefault, byteCount, &bytes) == errSecSuccess else { throw .randomFailed }
        return Data(bytes).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

public struct ConnectorTokenStore: Sendable {
    public static let account = "connector.token"
    public static let byteCount = 32

    private let secretStore: any SecretStore

    public init(secretStore: any SecretStore) {
        self.secretStore = secretStore
    }

    public func current() -> String? {
        guard let token = try? secretStore.readSecret(account: Self.account), !token.isEmpty else { return nil }
        return token
    }

    public func ensure() throws(ConnectorTokenError) -> String {
        if let existing = current() { return existing }
        return try rotate()
    }

    public func rotate() throws(ConnectorTokenError) -> String {
        let token = try ConnectorRandom.base64Url(byteCount: Self.byteCount)
        do {
            try secretStore.saveSecret(token, account: Self.account)
        } catch {
            throw .storageFailed
        }
        return token
    }
}
