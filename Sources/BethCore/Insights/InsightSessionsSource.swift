import Foundation

struct InsightSessionsSource: InsightSource {
    static let maximumFiles = 2000
    static let maximumAge: TimeInterval = 30 * 24 * 3600

    let claudeFolders: @Sendable () -> [String]

    func isEnabled(in selection: InsightSourceSelection) -> Bool { selection.sessions }

    func collect(context: InsightScanContext) async -> InsightSourceOutput {
        let fileSystem = context.fileSystem
        var candidates: [(path: String, modified: Date)] = []
        for folder in claudeFolders() {
            let projects = folder + "/projects"
            for project in fileSystem.list(directory: projects).allowedNames {
                for name in fileSystem.list(directory: projects + "/" + project).allowedNames where name.hasSuffix(".jsonl") {
                    let path = projects + "/" + project + "/" + name
                    guard let modified = fileSystem.modificationDate(at: path), context.now.timeIntervalSince(modified) <= Self.maximumAge else {
                        continue
                    }
                    candidates.append((path, modified))
                }
            }
        }
        candidates.sort { $0.modified > $1.modified }
        var sessions: [InsightParsedSession] = []
        for candidate in candidates.prefix(Self.maximumFiles) {
            guard !Task.isCancelled else { break }
            guard let data = fileSystem.readFile(at: candidate.path) else { continue }
            let id = ((candidate.path as NSString).lastPathComponent as NSString).deletingPathExtension
            sessions.append(InsightSessionParser.parse(data: data, input: InsightSessionParseInput(id: id, fallbackDate: candidate.modified)))
        }
        return InsightSourceOutput(sessions: sessions)
    }
}
