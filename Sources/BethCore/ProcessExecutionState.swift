import Foundation

struct ProcessExecutionState {
    var process: Process?
    var readers: [ProcessOutputReader] = []
    var output = Data()
    var errorOutput = Data()
    var openStreams = 2
    var exitCode: Int32?
    var continuation: CheckedContinuation<Result<CommandResult, any Error>, Never>?
    var isFinished = false
    var isCancelled = false
    var watchdog: WatchdogTimer?
    var holdsSlot = false
}

struct ProcessExecutionRelease {
    var continuation: CheckedContinuation<Result<CommandResult, any Error>, Never>?
    var readers: [ProcessOutputReader] = []
    var watchdog: WatchdogTimer?
    var holdsSlot = false
}
