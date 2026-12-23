import Foundation

public enum MetricKitDiagnosticKind: String, Codable, CaseIterable, Sendable {
    case hang
    case crash
    case cpuException
    case diskWriteException
    case appLaunch

    public var title: String {
        switch self {
        case .hang: "Hang"
        case .crash: "Crash"
        case .cpuException: "CPU exception"
        case .diskWriteException: "Disk write exception"
        case .appLaunch: "Slow launch"
        }
    }

    var payloadKey: String {
        switch self {
        case .hang: "hangDiagnostics"
        case .crash: "crashDiagnostics"
        case .cpuException: "cpuExceptionDiagnostics"
        case .diskWriteException: "diskWriteExceptionDiagnostics"
        case .appLaunch: "appLaunchDiagnostics"
        }
    }
}

public struct MetricKitPayload: Sendable {
    public var json: Data
    public var begin: Date?
    public var end: Date?

    public init(json: Data, begin: Date? = nil, end: Date? = nil) {
        self.json = json
        self.begin = begin
        self.end = end
    }
}

public struct MetricKitDiagnosticSummary: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var kind: MetricKitDiagnosticKind
    public var begin: Date
    public var end: Date
    public var appVersion = ""
    public var osVersion = ""
    public var exceptionType = ""
    public var signal = ""
    public var termination = ""
    public var durationSeconds: Double?
    public var measurements: [String] = []
    public var frames: [String] = []

    public var detail: String {
        var parts = [kind.title]
        if let durationSeconds { parts.append(String(format: "%.1f s", durationSeconds)) }
        if !exceptionType.isEmpty { parts.append("exception " + exceptionType) }
        if !signal.isEmpty { parts.append("signal " + signal) }
        parts.append(contentsOf: measurements)
        return parts.joined(separator: ", ")
    }

    public init(id: String, kind: MetricKitDiagnosticKind, begin: Date, end: Date) {
        self.id = id
        self.kind = kind
        self.begin = begin
        self.end = end
    }
}
