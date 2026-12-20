import Foundation

public struct InsightSourceSelection: Equatable, Sendable {
    public var skills: Bool
    public var sessions: Bool
    public var git: Bool
    public var apps: Bool

    public init(skills: Bool, sessions: Bool, git: Bool, apps: Bool) {
        self.skills = skills
        self.sessions = sessions
        self.git = git
        self.apps = apps
    }
}

public struct InsightScanRequest: Equatable, Sendable {
    public var roots: [String]
    public var sources: InsightSourceSelection
    public var trackedSignalKeys: Set<String>

    public init(roots: [String], sources: InsightSourceSelection, trackedSignalKeys: Set<String> = []) {
        self.roots = roots
        self.sources = sources
        self.trackedSignalKeys = trackedSignalKeys
    }
}

public struct InsightScanResult: Equatable, Sendable {
    public var insights: [Insight]
    public var skippedProtectedCount: Int
    public var skippedRepositoryCount: Int
    public var occurrences: [String: [Date]]
    public var unreadableSources: [String] = []

    public init(insights: [Insight], skippedProtectedCount: Int, skippedRepositoryCount: Int = 0, occurrences: [String: [Date]] = [:]) {
        self.insights = insights
        self.skippedProtectedCount = skippedProtectedCount
        self.skippedRepositoryCount = skippedRepositoryCount
        self.occurrences = occurrences
    }
}

public protocol InsightScanning: Sendable {
    func scan(request: InsightScanRequest) async -> InsightScanResult
}

public struct EmptyInsightScanner: InsightScanning {
    public init() {}

    public func scan(request: InsightScanRequest) async -> InsightScanResult {
        InsightScanResult(insights: [], skippedProtectedCount: 0)
    }
}
