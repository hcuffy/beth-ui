import Foundation

public enum InsightPathPolicy {
    private static let exactNames: Set<String> = [
        ".env", ".netrc", ".npmrc", ".pypirc", "kubeconfig", ".leakcheck", ".ssh", ".aws", ".gnupg", ".kube", ".git",
    ]
    private static let suffixes = [".pem", ".key", ".p12", ".keystore"]
    private static let prefixes = [".env.", "id_", "credentials"]
    private static let fragments = ["token", "secret"]

    public static func isProtectedName(_ name: String) -> Bool {
        let lowered = name.lowercased()
        guard !lowered.isEmpty else { return false }
        if exactNames.contains(lowered) || SecretDetector.isSecretLikePath(lowered) { return true }
        if suffixes.contains(where: { lowered.hasSuffix($0) }) { return true }
        if prefixes.contains(where: { lowered.hasPrefix($0) }) { return true }
        if fragments.contains(where: { lowered.contains($0) }) { return true }
        return lowered.hasPrefix("service-account") && lowered.hasSuffix(".json")
    }

    public static func isProtected(path: String) -> Bool {
        let components = path.split(separator: "/").map { String($0).lowercased() }
        if components.contains(where: isProtectedName) { return true }
        return zip(components, components.dropFirst()).contains { $0 == ".config" && $1 == "gh" }
    }
}
