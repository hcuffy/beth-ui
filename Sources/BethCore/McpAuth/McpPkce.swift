import CryptoKit
import Foundation
import Security

public struct McpPkce: Equatable, Sendable, CustomStringConvertible, CustomDebugStringConvertible {
    public var verifier: String
    public var challenge: String

    public var description: String { "McpPkce()" }
    public var debugDescription: String { description }

    public static func generate() throws(McpAuthError) -> McpPkce {
        let verifier = try randomToken(byteCount: 32)
        return McpPkce(verifier: verifier, challenge: challenge(for: verifier))
    }

    public static func challenge(for verifier: String) -> String {
        base64Url(Data(SHA256.hash(data: Data(verifier.utf8))))
    }

    public static func randomToken(byteCount: Int) throws(McpAuthError) -> String {
        var bytes = [UInt8](repeating: 0, count: byteCount)
        guard SecRandomCopyBytes(kSecRandomDefault, byteCount, &bytes) == errSecSuccess else { throw .randomFailed }
        return base64Url(Data(bytes))
    }

    static func base64Url(_ data: Data) -> String {
        data.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
