import Darwin

public enum TerminalEnding: Sendable {
    case closing
    case quitting
}

public struct TerminalForeground: Equatable, Sendable {
    public let shellProcessId: pid_t
    public let foregroundGroupId: pid_t

    public init(shellProcessId: pid_t, foregroundGroupId: pid_t) {
        self.shellProcessId = shellProcessId
        self.foregroundGroupId = foregroundGroupId
    }

    public init(shellProcessId: pid_t, terminalDescriptor: Int32) {
        self.init(shellProcessId: shellProcessId, foregroundGroupId: terminalDescriptor >= 0 ? tcgetpgrp(terminalDescriptor) : -1)
    }

    public var isRunningProgram: Bool {
        shellProcessId > 0 && foregroundGroupId > 0 && foregroundGroupId != shellProcessId
    }
}
