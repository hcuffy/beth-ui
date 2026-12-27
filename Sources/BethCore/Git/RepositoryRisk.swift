import Foundation

public struct RepositoryRisk: Sendable, Equatable {
    public let fingerprint: String
    public let findings: [RepositoryRiskFinding]
}

public struct RepositoryRiskFinding: Sendable, Equatable, Identifiable {
    public let id: String
    public let title: String
    public let detail: String

    init(location: String, title: String, detail: String) {
        let prefix = location.isEmpty ? "" : "\(location): "
        self.title = ControlCharacterSanitizer.singleLine(prefix + title)
        self.detail = ControlCharacterSanitizer.singleLine(detail)
        id = "\(self.title)\0\(self.detail)"
    }

    static func config(_ entry: GitConfigEntry, location: String) -> RepositoryRiskFinding {
        let shown = entry.key.hasSuffix(".extraheader") ? McpSecretClassifier.maskedPreview : hidingPasswords(entry.value)
        return RepositoryRiskFinding(location: location, title: hidingPasswords(entry.key), detail: shown)
    }

    private static func hidingPasswords(_ text: String) -> String {
        text.replacing(/:\/\/[^\/@\s]+@/, with: "://\(McpSecretClassifier.maskedPreview)@")
    }
}
