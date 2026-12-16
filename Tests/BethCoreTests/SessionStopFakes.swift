import BethCore
import Foundation
import Synchronization

@testable import BethCore

final class FakeProcessTable: ProcessLookup {
    private let storage: Mutex<[ClaudeProcess]>

    init(_ processes: [ClaudeProcess]) {
        storage = Mutex(processes)
    }

    var processes: [ClaudeProcess] { storage.withLock { $0 } }

    func remove(pid: Int) {
        storage.withLock { $0.removeAll { $0.pid == pid } }
    }

    func replace(_ process: ClaudeProcess) {
        storage.withLock { table in
            table.removeAll { $0.pid == process.pid }
            table.append(process)
        }
    }

    func detectProcesses(now: Date) async -> [ClaudeProcess]? {
        processes
    }

    func process(pid: Int, now: Date) async -> ClaudeProcess? {
        processes.first { $0.pid == pid }
    }
}

final class FakeSignaler: ProcessSignaling {
    private let table: FakeProcessTable
    private let diesOn: Set<ProcessSignal>
    private let result: ProcessSignalResult
    private let log = Mutex<[String]>([])

    init(table: FakeProcessTable, diesOn: Set<ProcessSignal>, result: ProcessSignalResult = .delivered) {
        self.table = table
        self.diesOn = diesOn
        self.result = result
    }

    var sent: [String] { log.withLock { $0 } }

    func send(_ signal: ProcessSignal, to pid: Int) -> ProcessSignalResult {
        log.withLock { $0.append("\(signal)-\(pid)") }
        if result == .delivered, diesOn.contains(signal) { table.remove(pid: pid) }
        return result
    }
}

enum StopFixtures {
    static let started = Date(timeIntervalSince1970: 2_000_000)

    static func process(
        pid: Int = 100, resumed: String? = nil, cwd: String = "/work/alpha", config: String = "/home/.claude", started: Date = started
    ) -> ClaudeProcess {
        ClaudeProcess(
            pid: pid, startedAt: started, resumedSessionId: resumed, isFork: false, cwd: cwd, configPath: config,
            arguments: "/usr/local/bin/claude" + (resumed.map { " --resume \($0)" } ?? ""))
    }

    static func session(id: String = SessionFixtures.firstId, cwd: String = "/work/alpha", modified: TimeInterval = 2_000_100) -> IndexedSession {
        SessionFixtures.session(id: id, cwd: cwd, modified: Date(timeIntervalSince1970: modified))
    }
}
