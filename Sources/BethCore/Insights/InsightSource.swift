import Foundation

struct InsightScanContext: Sendable {
    var request: InsightScanRequest
    var fileSystem: InsightGuardedFileSystem
    var now: Date
}

struct InsightSourceOutput: Sendable {
    var skills: [InsightSkillInfo]?
    var sessions: [InsightParsedSession]?
    var insights: [Insight] = []
    var occurrences: [String: [Date]] = [:]
    var skippedRepositoryCount = 0
    var unreadableSources: [String] = []
    var installedTools: InsightInstalledTools?
}

protocol InsightSource: Sendable {
    func isEnabled(in selection: InsightSourceSelection) -> Bool
    func collect(context: InsightScanContext) async -> InsightSourceOutput
}

struct InsightClaudeFolders: Sendable {
    let homeDirectory: String

    func paths() -> [String] {
        SessionDiscovery(homeDirectory: homeDirectory).configDirectories().map(\.path)
    }
}
