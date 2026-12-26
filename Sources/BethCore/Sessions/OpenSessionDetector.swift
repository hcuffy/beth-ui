import Foundation

public struct OpenSessionDetector: Sendable {
    let runner: any CommandRunner
    private let defaultConfigPath: String

    public init(runner: any CommandRunner, defaultConfigPath: String) {
        self.runner = runner
        self.defaultConfigPath = defaultConfigPath
    }

    public func detectProcesses(now: Date = Date()) async -> [ClaudeProcess]? {
        guard let listing = try? await runner.run(CommandRequest(executable: "/bin/ps", arguments: ["-axo", "pid=,etime=,command="])),
            listing.exitCode == 0
        else { return nil }
        var processes = ProcessListParser.parseProcesses(listing.standardOutput, now: now)
        guard !processes.isEmpty else { return [] }
        let pids = processes.map { String($0.pid) }.joined(separator: ",")
        let directoryOutput = try? await runner.run(CommandRequest(executable: "/usr/sbin/lsof", arguments: ["-a", "-p", pids, "-d", "cwd", "-Fpn"]))
        let directories = ProcessListParser.parseWorkingDirectories(directoryOutput?.standardOutput ?? "")
        for index in processes.indices {
            let pid = processes[index].pid
            processes[index].cwd = directories[pid]
            let environment = try? await runner.run(
                CommandRequest(executable: "/bin/ps", arguments: ["eww", "-o", "command=", "-p", String(pid)]))
            let output = environment?.standardOutput ?? ""
            processes[index].configPath =
                ProcessListParser.parseConfigPath(fromEnvironmentOutput: output, arguments: processes[index].arguments) ?? defaultConfigPath
        }
        return processes
    }
}

public enum OpenSessionMatcher {
    static func interactiveCounts(_ processes: [ClaudeProcess]) -> [String: Int] {
        processes.filter { !ProcessListParser.isHeadlessCommand($0.arguments) }.compactMap(\.cwd)
            .reduce(into: [:]) { counts, cwd in counts[cwd, default: 0] += 1 }
    }

    public static func openIds(processes: [ClaudeProcess], sessions: [IndexedSession]) -> Set<String> {
        let processes = processes.filter { !ProcessListParser.isMcpServerCommand($0.arguments) }
        var ids = Set(processes.filter { !$0.isFork }.compactMap(\.resumedSessionId))
        struct Group {
            var start: Date
            var count: Int
        }
        var groups: [String: (config: String, cwd: String, group: Group)] = [:]
        for process in processes where process.resumedSessionId == nil || process.isFork {
            guard let cwd = process.cwd, let config = process.configPath else { continue }
            let key = config + "|" + cwd
            var entry = groups[key] ?? (config, cwd, Group(start: process.startedAt, count: 0))
            entry.group.count += 1
            entry.group.start = min(entry.group.start, process.startedAt)
            groups[key] = entry
        }
        let newestFirst = sessions.sorted { $0.modified > $1.modified }
        for entry in groups.values {
            let candidates = newestFirst.filter {
                $0.summary.cwd == entry.cwd && $0.config.path == entry.config && $0.modified >= entry.group.start.addingTimeInterval(-1)
                    && !ids.contains($0.id)
            }
            for session in candidates.prefix(entry.group.count) { ids.insert(session.id) }
        }
        return ids
    }
}
