import Darwin
import Foundation

struct McpAuthUrlPolicy: Sendable {
    let allowsLocal: Bool

    init(serverUrl: URL) {
        allowsLocal = Self.isLocal(serverUrl)
    }

    init(resource: String) {
        allowsLocal = URL(string: resource).map(Self.isLocal) ?? false
    }

    static func isLocal(_ url: URL) -> Bool {
        CustomAccountValidator.normalizedHost(of: url).map(isLocalHost) ?? false
    }

    static func isAllowed(_ url: URL) -> Bool {
        guard let host = CustomAccountValidator.normalizedHost(of: url), url.user == nil, url.password == nil, url.fragment == nil
        else { return false }
        switch url.scheme?.lowercased() {
        case "https": return true
        case "http": return ["localhost", "127.0.0.1", "::1"].contains(host)
        default: return false
        }
    }

    func permits(_ url: URL) -> Bool {
        guard Self.isAllowed(url), let host = CustomAccountValidator.normalizedHost(of: url) else { return false }
        return allowsLocal || !Self.isLocalHost(host)
    }

    func validated(_ text: String, name: String) throws(McpAuthError) -> URL {
        guard let url = URL(string: text), permits(url) else { throw .insecureUrl(name) }
        return url
    }

    static func isLocalHost(_ host: String) -> Bool {
        let name = host.trimmingCharacters(in: CharacterSet(charactersIn: "[]")).lowercased()
        if name == "localhost" || name.hasSuffix(".localhost") { return true }
        var address4 = in_addr()
        if inet_pton(AF_INET, name, &address4) == 1 { return isLocal(octets: withUnsafeBytes(of: address4) { Array($0) }) }
        var address6 = in6_addr()
        if inet_pton(AF_INET6, name, &address6) == 1 { return isLocal(bytes: withUnsafeBytes(of: address6) { Array($0) }) }
        guard let last = name.split(separator: ".").last else { return false }
        return last.allSatisfy(\.isNumber) || last.hasPrefix("0x")
    }

    private static func isLocal(octets: [UInt8]) -> Bool {
        guard octets.count == 4 else { return false }
        let first = octets[0]
        let second = octets[1]
        switch first {
        case 0, 10, 127: return true
        case 100: return second & 0xC0 == 64
        case 169: return second == 254
        case 172: return second & 0xF0 == 16
        case 192: return second == 168
        default: return false
        }
    }

    private static func isLocal(bytes: [UInt8]) -> Bool {
        guard bytes.count == 16 else { return false }
        if bytes[0..<15].allSatisfy({ $0 == 0 }) { return bytes[15] <= 1 }
        if bytes[0..<10].allSatisfy({ $0 == 0 }), bytes[10] == 0xFF, bytes[11] == 0xFF { return isLocal(octets: Array(bytes[12..<16])) }
        if bytes[0] & 0xFE == 0xFC { return true }
        return bytes[0] == 0xFE && bytes[1] & 0xC0 == 0x80
    }
}
