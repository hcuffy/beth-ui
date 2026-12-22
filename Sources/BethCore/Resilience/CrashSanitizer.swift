import Foundation

public struct CrashSanitizer: Sendable {
    public static let redaction = "[redacted]"

    private let homeDirectory: String

    public init(homeDirectory: String = NSHomeDirectory()) {
        self.homeDirectory = homeDirectory
    }

    public func text(_ value: String) -> String {
        var result = ControlCharacterSanitizer.singleLine(value)
        if homeDirectory.count > 1 { result = result.replacingOccurrences(of: homeDirectory, with: "~") }
        result = replace(#"/Users/[^/\s]+"#, in: result, with: "~")
        result = replace(#"(crashReporterKey|sleepWakeUUID|bootSessionUUID|modelCode)\W+[\w,.\-]+"#, in: result, with: Self.redaction)
        result = replace(#"\b(Mac|MacBook|MacBookAir|MacBookPro|Macmini|MacPro|iMac)\d+,\d+\b"#, in: result, with: Self.redaction)
        result = replace(#"\b[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}\b"#, in: result, with: "[uuid]")
        return containsSecret(result) ? Self.redaction : result
    }

    public func summary(_ summary: CrashSummary) -> CrashSummary {
        CrashSummary(
            identity: .init(incidentId: summary.incidentId, timestamp: summary.timestamp, appVersion: text(summary.appVersion)),
            failure: .init(
                exceptionType: text(summary.exceptionType), signal: text(summary.signal), termination: text(summary.termination)),
            trace: .init(frames: summary.frames.map { text($0) }, attributedFeature: summary.attributedFeature))
    }

    private func containsSecret(_ value: String) -> Bool {
        let words = value.split(separator: " ", omittingEmptySubsequences: false).map { word in
            let isSymbolPath = word.range(of: #"^[-+]?[A-Z]\w*\.[A-Za-z_]"#, options: .regularExpression) != nil
            return isSymbolPath ? word.replacingOccurrences(of: ".", with: " ") : String(word)
        }
        return value.contains("eyJ") || SecretDetector.containsSecretLikeValue(words.joined(separator: " "))
    }

    private func replace(_ pattern: String, in value: String, with replacement: String) -> String {
        value.replacingOccurrences(of: pattern, with: replacement, options: .regularExpression)
    }
}

extension CrashSummary {
    public var copyText: String {
        let clean = CrashSanitizer().summary(self)
        let header = [
            "Beth crash report",
            "Time: \(clean.timestamp.formatted(.iso8601))",
            "Beth: \(clean.appVersion)",
            "Feature: \(clean.attributedFeature?.title ?? "Unknown")",
            "Exception: \(clean.exceptionType) \(clean.signal)",
            "Termination: \(clean.termination)",
        ]
        let frames = clean.frames.enumerated().map { "\($0.offset) \($0.element)" }
        return (header + [""] + frames).joined(separator: "\n")
    }
}
