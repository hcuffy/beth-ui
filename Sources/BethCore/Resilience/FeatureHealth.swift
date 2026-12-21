import Foundation

public struct CrashSummary: Codable, Equatable, Sendable {
    public let incidentId: String
    public let timestamp: Date
    public let appVersion: String
    public let exceptionType: String
    public let signal: String
    public let frames: [String]
    public let attributedFeature: FeatureId?
}

public enum PauseReason: Codable, Equatable, Sendable {
    case safeMode
    case quarantined(CrashSummary?)
    case user
}

public enum FeatureHealth: Codable, Equatable, Sendable {
    case running
    case retrying(ErrorReport, nextAttemptAt: Date)
    case faulted(ErrorReport)
    case paused(PauseReason)
}
