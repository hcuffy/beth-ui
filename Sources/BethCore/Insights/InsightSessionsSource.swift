import Foundation

struct InsightSessionLimits: Sendable {
    var maximumFiles = 2000
    var maximumTotalBytes = 256 * 1024 * 1024
    var t3BusyTimeoutMilliseconds: Int32 = 250
}

struct InsightSessionsSource: InsightSource {
    static let maximumAge: TimeInterval = 30 * 24 * 3600

    let locations: InsightSessionLocations
    var limits = InsightSessionLimits()
    var t3Reader: any InsightT3Reading = InsightT3InProcessReader()

    func isEnabled(in selection: InsightSourceSelection) -> Bool { selection.sessions }

    func collect(context: InsightScanContext) async -> InsightSourceOutput {
        let fileSystem = context.fileSystem
        let finder = InsightSessionCandidateFinder(fileSystem: fileSystem, now: context.now, maximumAge: Self.maximumAge)
        var sessions: [InsightParsedSession] = []
        var remainingBytes = limits.maximumTotalBytes
        for candidate in finder.candidates(in: locations).prefix(limits.maximumFiles) {
            guard !Task.isCancelled, remainingBytes > 0 else { break }
            guard let size = fileSystem.readableSize(at: candidate.path), size <= remainingBytes,
                let data = fileSystem.readFile(at: candidate.path)
            else { continue }
            remainingBytes -= data.count
            sessions.append(Self.parse(data: data, candidate: candidate))
            await Task.yield()
        }
        var output = InsightSourceOutput()
        if !Task.isCancelled, remainingBytes > 0, let database = finder.t3Database(homeDirectory: locations.homeDirectory) {
            var request = InsightT3ReadRequest(path: database, since: context.now - Self.maximumAge, byteBudget: remainingBytes)
            request.busyTimeoutMilliseconds = limits.t3BusyTimeoutMilliseconds
            let result = await t3Reader.read(request)
            sessions += result.sessions
            switch result.outcome {
            case .read: break
            case .busy: output.unreadableSources.append("T3 Code (database busy)")
            case .unreadable: output.unreadableSources.append("T3 Code (database not readable)")
            case .timedOut: output.unreadableSources.append("T3 Code (reader took too long)")
            case .failed: output.unreadableSources.append("T3 Code (reader failed)")
            case .cancelled: break
            }
        }
        output.sessions = InsightSessionEchoFilter.removingEchoes(sessions)
        return output
    }

    private static func parse(data: Data, candidate: InsightSessionCandidate) -> InsightParsedSession {
        let name = (candidate.path as NSString).lastPathComponent
        let baseName = (name as NSString).deletingPathExtension
        let id = candidate.tool == .claudeCode ? baseName : candidate.tool.rawValue + "-" + baseName
        let input = InsightSessionParseInput(id: id, fallbackDate: candidate.modified)
        switch candidate.tool {
        case .claudeCode, .t3Code: return InsightSessionParser.parse(data: data, input: input)
        case .cursor: return InsightCursorSessionParser.parse(data: data, input: input)
        case .codex: return InsightCodexSessionParser.parse(data: data, input: input)
        }
    }
}
