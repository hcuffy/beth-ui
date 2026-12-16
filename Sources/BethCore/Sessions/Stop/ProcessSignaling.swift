import Foundation

public enum ProcessSignal: Sendable, Equatable {
    case terminate
    case kill
}

public enum ProcessSignalResult: Sendable, Equatable {
    case delivered
    case noSuchProcess
    case denied
}

public protocol ProcessSignaling: Sendable {
    func send(_ signal: ProcessSignal, to pid: Int) -> ProcessSignalResult
}

public struct SystemProcessSignaler: ProcessSignaling {
    public init() {}

    public func send(_ signal: ProcessSignal, to pid: Int) -> ProcessSignalResult {
        guard pid > 1, let target = pid_t(exactly: pid) else { return .noSuchProcess }
        let number = signal == .terminate ? SIGTERM : SIGKILL
        if Darwin.kill(target, number) == 0 { return .delivered }
        return errno == ESRCH ? .noSuchProcess : .denied
    }
}

public protocol ProcessLookup: Sendable {
    func detectProcesses(now: Date) async -> [ClaudeProcess]?
    func process(pid: Int, now: Date) async -> ClaudeProcess?
}

extension OpenSessionDetector: ProcessLookup {
    public func process(pid: Int, now: Date) async -> ClaudeProcess? {
        guard pid > 1,
            let listing = try? await runner.run(CommandRequest(executable: "/bin/ps", arguments: ["-o", "pid=,etime=,command=", "-p", String(pid)])),
            listing.exitCode == 0
        else { return nil }
        return ProcessListParser.parseProcesses(listing.standardOutput, now: now).first { $0.pid == pid }
    }
}
