import Foundation
import Synchronization

private struct WatchdogTimer: @unchecked Sendable {
    let item: DispatchWorkItem

    init(_ action: @escaping @Sendable () -> Void) {
        item = DispatchWorkItem(block: action)
    }

    func cancel() {
        item.cancel()
    }
}

final class ProcessExecution: Sendable {
    private enum Stream {
        case standardOutput
        case standardError
    }

    private struct State {
        var process: Process?
        var pipes: [Pipe] = []
        var output = Data()
        var errorOutput = Data()
        var openStreams = 2
        var exitCode: Int32?
        var continuation: CheckedContinuation<Result<CommandResult, any Error>, Never>?
        var isFinished = false
        var isCancelled = false
        var watchdog: WatchdogTimer?
    }

    private static let killDelay: TimeInterval = 1
    private static let drainGrace: TimeInterval = 1

    private let request: CommandRequest
    private let timeout: TimeInterval
    private let state = Mutex(State())

    init(request: CommandRequest, timeout: TimeInterval) {
        self.request = request
        self.timeout = timeout
    }

    func start(continuation: CheckedContinuation<Result<CommandResult, any Error>, Never>) {
        let process = makeProcess()
        let outputPipe = Pipe()
        let errorPipe = Pipe()
        process.standardOutput = outputPipe
        process.standardError = errorPipe
        let inputPipe = request.standardInput == nil ? nil : Pipe()
        process.standardInput = inputPipe ?? FileHandle.nullDevice
        attach(outputPipe, stream: .standardOutput)
        attach(errorPipe, stream: .standardError)
        process.terminationHandler = { [weak self] finished in
            self?.processExited(code: finished.terminationStatus)
        }
        let outcome = state.withLock { state -> Result<Bool, any Error> in
            state.continuation = continuation
            guard !state.isCancelled, !state.isFinished else { return .success(false) }
            state.process = process
            state.pipes = [outputPipe, errorPipe]
            return Result { try process.run() }.map { true }
        }
        switch outcome {
        case .success(true):
            try? outputPipe.fileHandleForWriting.close()
            try? errorPipe.fileHandleForWriting.close()
            feed(inputPipe)
            armWatchdog()
        case .success(false):
            closeAll([outputPipe, errorPipe])
            finish(.failure(CancellationError()))
        case .failure(let error):
            closeAll([outputPipe, errorPipe])
            finish(.failure(CommandRunnerError.launchFailed(error.localizedDescription)))
        }
    }

    private func feed(_ pipe: Pipe?) {
        guard let pipe, let text = request.standardInput else { return }
        try? pipe.fileHandleForReading.close()
        let handle = pipe.fileHandleForWriting
        _ = fcntl(handle.fileDescriptor, F_SETNOSIGPIPE, 1)
        let data = Data(text.utf8)
        DispatchQueue.global().async {
            try? handle.write(contentsOf: data)
            try? handle.close()
        }
    }

    private func armWatchdog() {
        let watchdog = WatchdogTimer { [weak self] in
            self?.timeOut()
        }
        let isFinished = state.withLock { state -> Bool in
            state.watchdog = watchdog
            return state.isFinished
        }
        if isFinished {
            watchdog.cancel()
        } else {
            DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: watchdog.item)
        }
    }

    private func closeAll(_ pipes: [Pipe]) {
        for pipe in pipes {
            pipe.fileHandleForReading.readabilityHandler = nil
            try? pipe.fileHandleForReading.close()
            try? pipe.fileHandleForWriting.close()
        }
    }

    func cancel() {
        let shouldFinish = state.withLock { state -> Bool in
            state.isCancelled = true
            return state.continuation != nil
        }
        if shouldFinish {
            finish(.failure(CancellationError()))
            terminateProcess()
        }
    }

    private func makeProcess() -> Process {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: request.executable)
        process.arguments = request.arguments
        if let workingDirectory = request.workingDirectory {
            process.currentDirectoryURL = URL(fileURLWithPath: workingDirectory)
        }
        process.environment = ProcessInfo.processInfo.environment.merging(request.environmentOverrides) { _, override in override }
        return process
    }

    private func attach(_ pipe: Pipe, stream: Stream) {
        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty else {
                handle.readabilityHandler = nil
                self?.streamEnded()
                return
            }
            self?.append(data, to: stream)
        }
    }

    private func append(_ data: Data, to stream: Stream) {
        state.withLock { state in
            switch stream {
            case .standardOutput: state.output.append(data)
            case .standardError: state.errorOutput.append(data)
            }
        }
    }

    private func streamEnded() {
        state.withLock { $0.openStreams -= 1 }
        completeIfDone()
    }

    private func processExited(code: Int32) {
        state.withLock { $0.exitCode = code }
        completeIfDone()
        DispatchQueue.global().asyncAfter(deadline: .now() + Self.drainGrace) { [weak self] in
            self?.completeWithCollectedOutput()
        }
    }

    private func completeIfDone() {
        let result = state.withLock { state -> CommandResult? in
            guard let exitCode = state.exitCode, state.openStreams <= 0 else { return nil }
            return Self.result(from: state, exitCode: exitCode)
        }
        if let result {
            finish(.success(result))
        }
    }

    private func completeWithCollectedOutput() {
        let result = state.withLock { state -> CommandResult? in
            guard let exitCode = state.exitCode else { return nil }
            return Self.result(from: state, exitCode: exitCode)
        }
        if let result {
            finish(.success(result))
        }
    }

    private static func result(from state: State, exitCode: Int32) -> CommandResult {
        CommandResult(
            standardOutput: String(decoding: state.output, as: UTF8.self),
            standardError: String(decoding: state.errorOutput, as: UTF8.self),
            exitCode: exitCode
        )
    }

    private func timeOut() {
        finish(.failure(CommandRunnerError.timedOut))
        terminateProcess()
    }

    private func terminateProcess() {
        let process = state.withLock { $0.process }
        guard let process, process.isRunning else { return }
        process.terminate()
        DispatchQueue.global().asyncAfter(deadline: .now() + Self.killDelay) {
            if process.isRunning {
                kill(process.processIdentifier, SIGKILL)
            }
        }
    }

    private func finish(_ result: Result<CommandResult, any Error>) {
        let taken = state.withLock { state -> (CheckedContinuation<Result<CommandResult, any Error>, Never>?, [Pipe], WatchdogTimer?) in
            guard !state.isFinished else { return (nil, [], nil) }
            state.isFinished = true
            let continuation = state.continuation
            state.continuation = nil
            return (continuation, state.pipes, state.watchdog)
        }
        taken.2?.cancel()
        for pipe in taken.1 {
            pipe.fileHandleForReading.readabilityHandler = nil
            try? pipe.fileHandleForReading.close()
        }
        taken.0?.resume(returning: result)
    }
}
