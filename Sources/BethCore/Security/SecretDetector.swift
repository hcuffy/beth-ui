import Foundation

public enum SecretDetector {
    private static let nameMarkers = [
        "TOKEN", "KEY", "SECRET", "PASSWORD", "PASSWD", "PASSPHRASE", "AUTH", "COOKIE", "CREDENTIAL", "SESSION", "PRIVATE", "DSN",
        "BEARER", "SIGNATURE", "CERT",
    ]
    private static let nameWords: Set<String> = ["PAT", "PWD", "PASS", "JWT", "OTP"]
    private static let valuePrefixes = [
        "ghp_", "gho_", "ghu_", "ghs_", "ghr_", "github_pat_", "glpat-", "gldt-", "glrt-", "xoxa-", "xoxb-", "xoxp-", "xoxr-", "xoxs-",
        "xapp-", "sk-", "sk_live_", "sk_test_", "rk_live_", "pk_live_", "AKIA", "ASIA", "AIza", "ya29.", "lin_api_", "lin_oauth_", "ntn_",
        "secret_", "npm_", "pypi-", "dop_v1_", "SG.", "shpat_", "hf_",
    ]
    private static let schemePrefixes = ["bearer ", "basic ", "token "]
    private static let secretFlags: Set<String> = [
        "--token", "--api-key", "--apikey", "--api_key", "--key", "--secret", "--password", "--pass", "--passwd", "--auth", "--auth-token",
        "--access-token", "--bearer", "--client-secret", "--private-key", "--cookie", "--session", "--pat", "--oauth2-bearer",
    ]
    private static let userFlags: Set<String> = ["-u", "--user", "--proxy-user"]
    private static let shortHeaderFlag = "-H"
    private static let longHeaderFlags: Set<String> = ["--header", "--headers"]
    private static let secretFileSuffixes = [
        ".pem", ".key", ".p12", ".pfx", ".keystore", ".jks", ".tfvars", ".tfstate", ".kdbx", ".asc", ".gpg", ".ppk", ".der", ".crt",
    ]
    private static let secretFileNames: Set<String> = [
        ".netrc", ".npmrc", ".pypirc", ".pgpass", ".git-credentials", "kubeconfig", "credentials", ".htpasswd", "id_rsa", "id_dsa",
        "id_ecdsa", "id_ed25519", "secrets.yml", "secrets.yaml", "secrets.json",
    ]
    private static let secretFileWords = ["secret", "credential", "password", "token", "private"]

    public static func isSecretLikeName(_ name: String) -> Bool {
        let upper = name.uppercased()
        if nameMarkers.contains(where: { upper.contains($0) }) { return true }
        let words = upper.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
        return words.contains(where: { nameWords.contains($0) })
    }

    public static func isSecretLikeValue(_ value: String) -> Bool {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 8 else { return false }
        let lowered = trimmed.lowercased()
        if schemePrefixes.contains(where: { lowered.hasPrefix($0) }) && trimmed.count >= 16 { return true }
        if trimmed.contains("-----BEGIN") && trimmed.contains("PRIVATE KEY") { return true }
        if valuePrefixes.contains(where: { trimmed.hasPrefix($0) }) && trimmed.count >= 12 { return true }
        if hasEmbeddedCredentials(trimmed) { return true }
        if isJsonWebToken(trimmed) { return true }
        return isHighEntropyToken(trimmed)
    }

    public static func containsSecretLikeValue(_ text: String) -> Bool {
        if text.contains("-----BEGIN") && text.contains("PRIVATE KEY") { return true }
        let separators = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "\"'`,;()[]{}<>"))
        for line in text.split(whereSeparator: \.isNewline) {
            if SecretAssignment.isPresent(in: line) { return true }
            let lowered = line.lowercased()
            if let range = schemePrefixes.lazy.compactMap({ lowered.range(of: $0) }).first {
                let next = lowered[range.upperBound...].components(separatedBy: separators).first { !$0.isEmpty } ?? ""
                if next.count >= 16 && next.contains(where: \.isNumber) { return true }
            }
            let tokens = line.components(separatedBy: separators).filter { !$0.isEmpty }
            if lowered.contains("curl") && !userCredentialIndices(tokens).isEmpty { return true }
            for token in tokens {
                let candidate = token.split(separator: "=", maxSplits: 1).last.map(String.init) ?? token
                if isSecretLikeValue(candidate) || isSecretLikeValue(token) { return true }
            }
        }
        return false
    }

    public static func isSecretLikePath(_ path: String) -> Bool {
        let name = URL(fileURLWithPath: path).lastPathComponent.lowercased()
        if name == ".env" || name.hasPrefix(".env.") || name.hasSuffix(".env") { return true }
        if secretFileNames.contains(name) { return true }
        if name.hasPrefix("id_rsa") || name.hasPrefix("id_ed25519") || name.hasPrefix("id_ecdsa") { return true }
        if secretFileSuffixes.contains(where: { name.hasSuffix($0) }) { return true }
        return secretFileWords.contains(where: { name.contains($0) })
    }

    public static func secretArgumentIndices(_ arguments: [String]) -> Set<Int> {
        var indices = userCredentialIndices(arguments)
        for (index, argument) in arguments.enumerated() {
            let lowered = argument.lowercased()
            if let equals = lowered.firstIndex(of: "="), lowered.hasPrefix("-") {
                let flag = String(lowered[..<equals])
                if secretFlags.contains(flag) || isSecretLikeName(flag) { indices.insert(index) }
            } else if secretFlags.contains(lowered), index + 1 < arguments.count {
                indices.insert(index + 1)
            }
            if isHeaderFlag(argument), index + 1 < arguments.count, isSecretHeader(arguments[index + 1]) {
                indices.insert(index + 1)
            }
            if isSecretHeaderAssignment(argument) || isSecretAttachedHeader(argument) || isSecretLikeValue(argument)
                || containsSecretLikeValue(argument)
            {
                indices.insert(index)
            }
        }
        return indices
    }

    private static func userCredentialIndices(_ arguments: [String]) -> Set<Int> {
        var indices: Set<Int> = []
        for (index, argument) in arguments.enumerated() {
            if isUserFlag(argument), index + 1 < arguments.count, isUserCredential(arguments[index + 1]) {
                indices.insert(index + 1)
            }
            let parts = argument.split(separator: "=", maxSplits: 1).map(String.init)
            if parts.count == 2, userFlags.contains(parts[0]), isUserCredential(parts[1]) { indices.insert(index) }
            if argument.hasPrefix("-u"), argument.count > 2, isUserCredential(String(argument.dropFirst(2))) { indices.insert(index) }
        }
        return indices
    }

    private static func isUserFlag(_ argument: String) -> Bool {
        userFlags.contains(argument) || argument.wholeMatch(of: /-[A-Za-z]{1,6}[uU]/) != nil || argument == "-U"
    }

    private static func isUserCredential(_ value: String) -> Bool {
        let parts = value.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
        guard parts.count == 2, !parts[1].isEmpty, !parts[1].hasPrefix(":"), !value.hasPrefix("+"), !value.hasPrefix("-") else { return false }
        guard !parts[1].hasPrefix("$"), !parts[1].hasPrefix("/") else { return false }
        return !parts.allSatisfy { $0.allSatisfy(\.isNumber) }
    }

    private static func isSecretHeaderAssignment(_ argument: String) -> Bool {
        let parts = argument.split(separator: "=", maxSplits: 1).map(String.init)
        return parts.count == 2 && isHeaderFlag(parts[0]) && isSecretHeader(parts[1])
    }

    private static func isHeaderFlag(_ argument: String) -> Bool {
        argument == shortHeaderFlag || longHeaderFlags.contains(argument.lowercased())
    }

    private static func isSecretAttachedHeader(_ argument: String) -> Bool {
        argument.hasPrefix(shortHeaderFlag) && isSecretHeader(String(argument.dropFirst(shortHeaderFlag.count)))
    }

    private static func isSecretHeader(_ header: String) -> Bool {
        let parts = header.split(separator: ":", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
        guard parts.count == 2, !parts[1].isEmpty else { return false }
        return isSecretLikeName(parts[0]) || isSecretLikeValue(parts[1])
    }

    private static func hasEmbeddedCredentials(_ value: String) -> Bool {
        guard value.contains("://"), let components = URLComponents(string: value) else { return false }
        if components.password?.isEmpty == false { return true }
        if let user = components.user, isSecretUserName(user) { return true }
        return (components.queryItems ?? []).contains { item in
            isSecretLikeName(item.name) && (item.value?.count ?? 0) >= 8
        }
    }

    private static func isSecretUserName(_ user: String) -> Bool {
        if valuePrefixes.contains(where: { user.hasPrefix($0) }) && user.count >= 12 { return true }
        return isJsonWebToken(user) || isHighEntropyToken(user)
    }

    private static func isJsonWebToken(_ value: String) -> Bool {
        let parts = value.split(separator: ".", omittingEmptySubsequences: false)
        return value.hasPrefix("eyJ") && parts.count == 3 && parts.allSatisfy { $0.count >= 4 }
    }

    private static func isHighEntropyToken(_ value: String) -> Bool {
        guard !value.contains("/") else { return isSlashBase64Token(value) }
        guard value.count >= 24 else { return false }
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "_-+=."))
        guard value.unicodeScalars.allSatisfy({ allowed.contains($0) }) else { return false }
        let hasDigit = value.contains(where: \.isNumber)
        let hasLower = value.contains(where: \.isLowercase)
        let hasUpper = value.contains(where: \.isUppercase)
        let classes = [hasDigit, hasLower, hasUpper].filter { $0 }.count
        guard classes >= 2, hasDigit else { return false }
        return shannonEntropy(value) >= 3.5
    }

    private static func isSlashBase64Token(_ value: String) -> Bool {
        guard value.count >= 32, !value.hasPrefix("/"), value.wholeMatch(of: /[A-Za-z0-9+\/]+={0,2}/) != nil else { return false }
        let isPathLike = value.split(separator: "/").contains { $0.wholeMatch(of: /[A-Z]?[a-z]{2,}(?:[A-Z][a-z]{2,})*[0-9]{0,4}/) != nil }
        guard !isPathLike else { return false }
        let hasAllClasses = value.contains(where: \.isNumber) && value.contains(where: \.isLowercase) && value.contains(where: \.isUppercase)
        return hasAllClasses && shannonEntropy(value) >= 3.5
    }

    private static func shannonEntropy(_ value: String) -> Double {
        var counts: [Character: Int] = [:]
        for character in value { counts[character, default: 0] += 1 }
        let length = Double(value.count)
        return counts.values.reduce(0) { total, count in
            let probability = Double(count) / length
            return total - probability * log2(probability)
        }
    }
}
