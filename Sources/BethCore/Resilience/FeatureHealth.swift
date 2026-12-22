import Foundation

public struct CrashSummary: Codable, Equatable, Sendable {
    public struct Identity: Equatable, Sendable {
        public var incidentId: String
        public var timestamp: Date
        public var appVersion: String

        public init(incidentId: String, timestamp: Date, appVersion: String) {
            self.incidentId = incidentId
            self.timestamp = timestamp
            self.appVersion = appVersion
        }
    }

    public struct Failure: Equatable, Sendable {
        public var exceptionType: String
        public var signal: String
        public var termination: String

        public init(exceptionType: String, signal: String, termination: String = "") {
            self.exceptionType = exceptionType
            self.signal = signal
            self.termination = termination
        }
    }

    public let incidentId: String
    public let timestamp: Date
    public let appVersion: String
    public let exceptionType: String
    public let signal: String
    public let termination: String
    public let frames: [String]
    public let attributedFeature: FeatureId?

    public init(identity: Identity, failure: Failure, trace: Trace) {
        incidentId = identity.incidentId
        timestamp = identity.timestamp
        appVersion = identity.appVersion
        exceptionType = failure.exceptionType
        signal = failure.signal
        termination = failure.termination
        frames = trace.frames
        attributedFeature = trace.attributedFeature
    }

    public struct Trace: Equatable, Sendable {
        public var frames: [String]
        public var attributedFeature: FeatureId?

        public init(frames: [String], attributedFeature: FeatureId? = nil) {
            self.frames = frames
            self.attributedFeature = attributedFeature
        }
    }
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
