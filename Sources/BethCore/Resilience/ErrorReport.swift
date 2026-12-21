import Foundation

public struct ErrorReport: Codable, Equatable, Sendable {
    public struct Content: Equatable, Sendable {
        public var title: String
        public var message: String
        public var detail: String

        public init(title: String, message: String, detail: String = "") {
            self.title = title
            self.message = message
            self.detail = detail
        }
    }

    public struct Occurrence: Equatable, Sendable {
        public var occurredAt: Date
        public var appVersion: String
        public var osVersion: String

        public init(occurredAt: Date, appVersion: String, osVersion: String) {
            self.occurredAt = occurredAt
            self.appVersion = appVersion
            self.osVersion = osVersion
        }
    }

    public let feature: FeatureId
    public let title: String
    public let message: String
    public let detail: String
    public let occurredAt: Date
    public let appVersion: String
    public let osVersion: String
    public var repeatCount: Int

    public init(feature: FeatureId, content: Content, occurrence: Occurrence) {
        self.feature = feature
        title = Self.redacted(ControlCharacterSanitizer.singleLine(content.title))
        message = Self.redacted(ControlCharacterSanitizer.sanitized(content.message))
        detail = Self.redacted(ControlCharacterSanitizer.sanitized(content.detail))
        occurredAt = occurrence.occurredAt
        appVersion = ControlCharacterSanitizer.singleLine(occurrence.appVersion)
        osVersion = ControlCharacterSanitizer.singleLine(occurrence.osVersion)
        repeatCount = 1
    }

    public var copyText: String {
        var header = [
            title,
            "Feature: \(feature.title)",
            "Time: \(occurredAt.formatted(.iso8601))",
            "Beth: \(appVersion)",
            "macOS: \(osVersion)",
        ]
        if repeatCount > 1 { header.append("Repeated: \(repeatCount) times") }
        let sections = [header.joined(separator: "\n"), message, detail].filter { !$0.isEmpty }
        return Self.redacted(ControlCharacterSanitizer.sanitized(sections.joined(separator: "\n\n")))
    }

    private static func redacted(_ text: String) -> String {
        SecretDetector.containsSecretLikeValue(text) ? "" : text
    }
}
