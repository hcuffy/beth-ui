import Foundation

struct InsightSessionsSource: InsightSource {
    static let maximumFiles = 2000
    static let maximumTotalBytes = 256 * 1024 * 1024
    static let maximumAge: TimeInterval = 30 * 24 * 3600

    let locations: InsightSessionLocations

    func isEnabled(in selection: InsightSourceSelection) -> Bool { selection.sessions }

    func collect(context: InsightScanContext) async -> InsightSourceOutput {
        let fileSystem = context.fileSystem
        let finder = InsightSessionCandidateFinder(fileSystem: fileSystem, now: context.now, maximumAge: Self.maximumAge)
        var sessions: [InsightParsedSession] = []
        var remainingBytes = Self.maximumTotalBytes
        for candidate in finder.candidates(in: locations).prefix(Self.maximumFiles) {
            guard !Task.isCancelled, remainingBytes > 0 else { break }
            guard let data = fileSystem.readFile(at: candidate.path) else { continue }
            remainingBytes -= data.count
            sessions.append(Self.parse(data: data, candidate: candidate))
            await Task.yield()
        }
        if !Task.isCancelled, let database = finder.t3Database(homeDirectory: locations.homeDirectory) {
            let since = context.now - Self.maximumAge
            sessions += InsightT3SessionReader().sessions(databasePath: database, since: since)
        }
        return InsightSourceOutput(sessions: InsightSessionEchoFilter.removingEchoes(sessions))
    }

    private static func parse(data: Data, candidate: InsightSessionCandidate) -> InsightParsedSession {
        let name = (candidate.path as NSString).lastPathComponent
        let id = (candidate.tool.rawValue + "-" + (name as NSString).deletingPathExtension)
        let input = InsightSessionParseInput(
            id: candidate.tool == .claudeCode ? (name as NSString).deletingPathExtension : id, fallbackDate: candidate.modified)
        switch candidate.tool {
        case .claudeCode, .t3Code: return InsightSessionParser.parse(data: data, input: input)
        case .cursor: return InsightCursorSessionParser.parse(data: data, input: input)
        case .codex: return InsightCodexSessionParser.parse(data: data, input: input)
        }
    }
}
