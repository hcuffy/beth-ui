import Foundation

public struct RepositoryRisk: Sendable, Equatable {
    public let fingerprint: String
    public let findings: [RepositoryRiskFinding]

    init(fingerprint: String, findings: [RepositoryRiskFinding]) {
        self.fingerprint = fingerprint
        self.findings = findings.enumerated().map { $0.element.numbered($0.offset) }
    }
}

public struct RepositoryRiskFinding: Sendable, Equatable, Identifiable {
    public private(set) var id = 0
    public let title: String
    public let detail: String

    init(location: String, title: String, detail: String) {
        let prefix = location.isEmpty ? "" : "\(location): "
        self.title = ControlCharacterSanitizer.singleLine(prefix + title)
        self.detail = ControlCharacterSanitizer.singleLine(detail)
    }

    fileprivate func numbered(_ number: Int) -> RepositoryRiskFinding {
        var copy = self
        copy.id = number
        return copy
    }

    static func config(_ entry: GitConfigEntry, location: String) -> RepositoryRiskFinding {
        let shown = entry.key.hasSuffix(".extraheader") ? McpSecretClassifier.maskedPreview : hidingPasswords(entry.value)
        return RepositoryRiskFinding(location: location, title: hidingPasswords(entry.key), detail: shown)
    }

    private static func hidingPasswords(_ text: String) -> String {
        text.replacing(/:\/\/[^\/@\s]+@/, with: "://\(McpSecretClassifier.maskedPreview)@")
    }
}
