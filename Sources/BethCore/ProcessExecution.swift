import Foundation
import Synchronization

final class ProcessExecution: Sendable {
    private enum Stream {
        case standardOutput
        case standardError
    }

    private typealias State = ProcessExecutionState
    private typealias Released = ProcessExecutionRelease

    private static let launchQueue = DispatchQueue(
        label: "io.github.hcuffy.beth.process-launch", qos: .userInitiated, attributes: .concurrent)
    private static let killDelay: TimeInterval = 1
    private static let drainGrace: TimeInterval = 1

    private let request: CommandRequest
    private let timeout: TimeInterval
    private let state = Mutex(State())

    init(request: CommandRequest, timeout: TimeInterval) {
        self.request = request
        self.timeout = timeout
    }

    func begin(continuation: CheckedContinuation<Result<CommandResult, any Error>, Never>) {
        let isAlreadyCancelled = state.withLock { state -> Bool in
            state.continuation = continuation
            return state.isCancelled
        }
        guard !isAlreadyCancelled else {
            finish(.failure(CancellationError()))
            return
        }
        armWatchdog()
        ProcessSlotGate.shared.acquire { [self] in Self.launchQueue.async { [self] in launch() } }
    }

    private func launch() {
        let isActive = state.withLock { state -> Bool in
            guard !state.isFinished else { return false }
            state.holdsSlot = true
            return true
        }
        guard isActive else {
            ProcessSlotGate.shared.release()
            return
        }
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
        let isReserved = state.withLock { state -> Bool in
            guard !state.isCancelled, !state.isFinished else { return false }
            state.process = process
            state.pipes = [outputPipe, errorPipe]
            return true
        }
        let unusedPipes = [outputPipe, errorPipe] + (inputPipe.map { [$0] } ?? [])
        guard isReserved else {
            closeAll(unusedPipes)
            finish(.failure(CancellationError()))
            return
        }
        do {
            try process.run()
        } catch {
            closeAll(unusedPipes)
            finish(.failure(CommandRunnerError.launchFailed(error.localizedDescription)))
            return
        }
        try? outputPipe.fileHandleForWriting.close()
        try? errorPipe.fileHandleForWriting.close()
        feed(inputPipe)
        if state.withLock({ $0.isFinished || $0.isCancelled }) {
            terminateProcess()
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
        let released = state.withLock { state -> Released in
            guard !state.isFinished else { return Released() }
            state.isFinished = true
            let released = Released(
                continuation: state.continuation, pipes: state.pipes, watchdog: state.watchdog, holdsSlot: state.holdsSlot)
            state.continuation = nil
            state.holdsSlot = false
            return released
        }
        released.watchdog?.cancel()
        for pipe in released.pipes {
            pipe.fileHandleForReading.readabilityHandler = nil
            try? pipe.fileHandleForReading.close()
        }
        if released.holdsSlot { ProcessSlotGate.shared.release() }
        released.continuation?.resume(returning: result)
    }
}
