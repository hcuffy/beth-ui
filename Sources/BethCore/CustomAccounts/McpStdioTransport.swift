import Foundation

actor McpStdioTransport: McpTransport {
    private static let politeExitWait: Duration = .milliseconds(300)
    private static let terminateWait: Duration = .seconds(1)

    private let process = Process()
    private let standardInput = Pipe()
    private let standardOutput = Pipe()
    private let standardError = Pipe()
    private let collector = McpStreamCollector()
    private var isClosed = false
    private var closing: Task<Void, Never>?

    init(spec: McpLaunchSpec, resolver: ExecutableResolver = ExecutableResolver()) throws(McpTestError) {
        guard let executable = resolver.resolve(spec.command) else {
            throw .launchFailed("\(spec.command) was not found or is not executable.")
        }
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = spec.arguments
        var environment = ProcessInfo.processInfo.environment
        environment["PATH"] = resolver.pathValue
        process.environment = environment.merging(spec.environment) { _, override in override }
        process.standardInput = standardInput
        process.standardOutput = standardOutput
        process.standardError = standardError
        _ = fcntl(standardInput.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
        let collector = collector
        standardOutput.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            guard !data.isEmpty else {
                handle.readabilityHandler = nil
                collector.outputEnded()
                return
            }
            collector.consumeOutput(data)
        }
        standardError.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            guard !data.isEmpty else {
                handle.readabilityHandler = nil
                collector.errorEnded()
                return
            }
            collector.consumeError(data)
        }
        do {
            try process.run()
        } catch {
            Self.closeAll([standardInput, standardOutput, standardError])
            throw .launchFailed(error.localizedDescription)
        }
        try? standardOutput.fileHandleForWriting.close()
        try? standardError.fileHandleForWriting.close()
        try? standardInput.fileHandleForReading.close()
    }

    func send(_ message: Data, expectingResponseTo id: Int?) async throws -> Data? {
        guard !isClosed else { throw McpTestError.closed }
        do {
            try standardInput.fileHandleForWriting.write(contentsOf: message + Data([0x0A]))
        } catch {
            throw collector.failure ?? McpTestError.closed
        }
        guard let id else { return nil }
        while let line = await collector.nextLine() {
            if JsonRpc.responseId(of: line) == id { return line }
        }
        throw collector.failure ?? McpTestError.closed
    }

    func standardErrorTail() -> String? {
        collector.errorTail
    }

    func close() async {
        if let closing {
            await closing.value
            return
        }
        isClosed = true
        let task = Task { await self.shutDown() }
        closing = task
        await task.value
    }

    private func shutDown() async {
        try? standardInput.fileHandleForWriting.close()
        collector.finishOutput()
        if await !waitForExit(Self.politeExitWait) {
            process.terminate()
            if await !waitForExit(Self.terminateWait) {
                kill(process.processIdentifier, SIGKILL)
                _ = await waitForExit(Self.terminateWait)
            }
        }
        standardOutput.fileHandleForReading.readabilityHandler = nil
        standardError.fileHandleForReading.readabilityHandler = nil
        try? standardOutput.fileHandleForReading.close()
        try? standardError.fileHandleForReading.close()
    }

    private func waitForExit(_ limit: Duration) async -> Bool {
        let deadline = ContinuousClock.now + limit
        while process.isRunning {
            if ContinuousClock.now >= deadline { return false }
            try? await Task.sleep(for: .milliseconds(20))
        }
        return true
    }

    private static func closeAll(_ pipes: [Pipe]) {
        for pipe in pipes {
            pipe.fileHandleForReading.readabilityHandler = nil
            try? pipe.fileHandleForReading.close()
            try? pipe.fileHandleForWriting.close()
        }
    }
}
