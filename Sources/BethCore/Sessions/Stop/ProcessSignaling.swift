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

public enum ProcessLookupResult: Sendable, Equatable {
    case found(ClaudeProcess)
    case absent
    case failed
}

public protocol ProcessLookup: Sendable {
    func detectProcesses(now: Date) async -> [ClaudeProcess]?
    func process(pid: Int, now: Date) async -> ProcessLookupResult
}

extension OpenSessionDetector {
    public func process(pid: Int, now: Date) async -> ProcessLookupResult {
        guard pid > 1 else { return .absent }
        let request = CommandRequest(executable: "/bin/ps", arguments: ["-o", "pid=,etime=,command=", "-p", String(pid)])
        guard let listing = try? await runner.run(request) else { return .failed }
        if listing.exitCode == 0 {
            return ProcessListParser.parseProcesses(listing.standardOutput, now: now).first { $0.pid == pid }.map { .found($0) } ?? .absent
        }
        let isEmpty = listing.standardOutput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return listing.exitCode == 1 && isEmpty ? .absent : .failed
    }
}

extension OpenSessionDetector: ProcessLookup {}
