import CryptoKit
import Foundation

public struct MetricKitPayloadParser: Sendable {
    static let maximumPayloadBytes = 8 * 1024 * 1024
    static let maximumDiagnosticsPerKind = 20
    static let maximumFrames = 12
    static let maximumDepth = 64
    static let maximumFieldLength = 160

    private let sanitizer: CrashSanitizer
    private let now: @Sendable () -> Date
    private let timeZone: TimeZone

    public init(sanitizer: CrashSanitizer = CrashSanitizer(), now: @escaping @Sendable () -> Date = { Date() }, timeZone: TimeZone = .current) {
        self.sanitizer = sanitizer
        self.now = now
        self.timeZone = timeZone
    }

    public func summaries(from json: Data) -> [MetricKitDiagnosticSummary] {
        summaries(from: MetricKitPayload(json: json))
    }

    public func summaries(from payload: MetricKitPayload) -> [MetricKitDiagnosticSummary] {
        guard payload.json.count <= Self.maximumPayloadBytes,
            let root = (try? JSONSerialization.jsonObject(with: payload.json)) as? [String: Any]
        else { return [] }
        let begin = payload.begin ?? MetricKitTimestamp.date(root["timeStampBegin"], in: timeZone) ?? now()
        let end = payload.end ?? MetricKitTimestamp.date(root["timeStampEnd"], in: timeZone) ?? begin
        return MetricKitDiagnosticKind.allCases.flatMap { kind in
            let entries = (root[kind.payloadKey] as? [Any]) ?? []
            return entries.prefix(Self.maximumDiagnosticsPerKind).compactMap { entry in
                (entry as? [String: Any]).map { summary(of: $0, kind: kind, interval: (begin, end)) }
            }
        }
    }

    private func summary(of entry: [String: Any], kind: MetricKitDiagnosticKind, interval: (begin: Date, end: Date)) -> MetricKitDiagnosticSummary {
        let metadata = (entry["diagnosticMetaData"] as? [String: Any]) ?? [:]
        let frames = MetricKitCallStack.frames(from: entry["callStackTree"], limit: Self.maximumFrames, depth: Self.maximumDepth)
        var result = MetricKitDiagnosticSummary(id: "", kind: kind, begin: interval.begin, end: interval.end)
        result.appVersion = field(metadata, "appVersion")
        result.osVersion = field(metadata, "osVersion")
        result.exceptionType = field(metadata, "exceptionType")
        result.signal = field(metadata, "signal")
        result.termination = field(metadata, "terminationReason")
        result.durationSeconds = MetricKitMeasurement.seconds(metadata["hangDuration"] ?? metadata["launchDuration"])
        result.measurements = measurements(metadata)
        result.frames = frames.map { sanitizer.text($0) }
        result.id = Self.identifier(for: result)
        return result
    }

    private func measurements(_ metadata: [String: Any]) -> [String] {
        [("totalCPUTime", "CPU"), ("totalSampledTime", "sampled"), ("writesCaused", "writes")].compactMap { key, label in
            let value = MetricKitMeasurement.text(metadata[key])
            return value.isEmpty ? nil : label + " " + sanitizer.text(value)
        }
    }

    private func field(_ metadata: [String: Any], _ key: String) -> String {
        guard let value = metadata[key] else { return "" }
        let text = (value as? String) ?? (value as? NSNumber)?.stringValue ?? ""
        return String(sanitizer.text(text).prefix(Self.maximumFieldLength))
    }

    static func identifier(for summary: MetricKitDiagnosticSummary) -> String {
        let source = [
            summary.kind.rawValue, String(Int(summary.begin.timeIntervalSince1970)), summary.exceptionType, summary.signal,
            summary.durationSeconds.map { String(format: "%.3f", $0) } ?? "", summary.frames.joined(separator: "|"),
        ].joined(separator: "\n")
        return SHA256.hash(data: Data(source.utf8)).prefix(10).map { String(format: "%02x", $0) }.joined()
    }
}
