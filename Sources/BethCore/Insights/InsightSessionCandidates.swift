import Foundation

struct InsightSessionCandidate: Equatable, Sendable {
    var path: String
    var modified: Date
    var tool: InsightSessionTool
}

struct InsightSessionLocations: Sendable {
    var claudeFolders: @Sendable () -> [String]
    var homeDirectory: String
}

struct InsightSessionCandidateFinder {
    let fileSystem: InsightGuardedFileSystem
    let now: Date
    let maximumAge: TimeInterval

    func candidates(in locations: InsightSessionLocations) -> [InsightSessionCandidate] {
        var found: [InsightSessionCandidate] = []
        for folder in locations.claudeFolders() {
            let projects = folder + "/projects"
            for project in fileSystem.list(directory: projects).allowedNames {
                found += files(in: projects + "/" + project, tool: .claudeCode, suffix: ".jsonl")
            }
        }
        let cursorProjects = locations.homeDirectory + "/.cursor/projects"
        for project in fileSystem.list(directory: cursorProjects).allowedNames {
            let transcripts = cursorProjects + "/" + project + "/agent-transcripts"
            for session in fileSystem.list(directory: transcripts).allowedNames {
                found += files(in: transcripts + "/" + session, tool: .cursor, suffix: ".jsonl")
            }
        }
        found += codexFiles(root: locations.homeDirectory + "/.codex/sessions")
        return found.sorted { $0.modified != $1.modified ? $0.modified > $1.modified : $0.path < $1.path }
    }

    func t3Database(homeDirectory: String) -> String? {
        fileSystem.readablePath(homeDirectory + "/.t3/userdata/statev2.sqlite")
    }

    private func codexFiles(root: String) -> [InsightSessionCandidate] {
        var found: [InsightSessionCandidate] = []
        for year in fileSystem.list(directory: root).allowedNames {
            for month in fileSystem.list(directory: root + "/" + year).allowedNames {
                for day in fileSystem.list(directory: root + "/" + year + "/" + month).allowedNames {
                    found += files(in: [root, year, month, day].joined(separator: "/"), tool: .codex, suffix: ".jsonl")
                }
            }
        }
        return found
    }

    private func files(in directory: String, tool: InsightSessionTool, suffix: String) -> [InsightSessionCandidate] {
        fileSystem.list(directory: directory).allowedNames.compactMap { name in
            guard name.hasSuffix(suffix) else { return nil }
            let path = directory + "/" + name
            guard let modified = fileSystem.modificationDate(at: path), now.timeIntervalSince(modified) <= maximumAge else { return nil }
            return InsightSessionCandidate(path: path, modified: modified, tool: tool)
        }
    }
}
