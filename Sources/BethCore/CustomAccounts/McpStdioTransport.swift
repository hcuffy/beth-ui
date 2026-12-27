import Foundation

actor McpStdioTransport: McpTransport {
    private static let politeExitWait: Duration = .milliseconds(300)
    private static let terminateWait: Duration = .seconds(1)
    private static let writeQueue = DispatchQueue(label: "io.github.hcuffy.beth.mcp-stdin", attributes: .concurrent)

    private let process = Process()
    private let standardInput = Pipe()
    private let standardOutput = Pipe()
    private let standardError = Pipe()
    private let collector = McpStreamCollector()
    private let children: McpChildProcesses
    private var isClosed = false
    private var closing: Task<Void, Never>?
    private var pendingWrite: Task<Bool, Never>?

    init(
        spec: McpLaunchSpec, resolver: ExecutableResolver = ExecutableResolver(), children: McpChildProcesses = .shared
    ) throws(McpTestError) {
        guard let executable = resolver.resolve(spec.command) else {
            throw .launchFailed("\(spec.command) was not found or is not executable.")
        }
        self.children = children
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
        process.terminationHandler = { children.removeIfExited($0.processIdentifier) }
        do {
            try process.run()
        } catch {
            Self.closeAll([standardInput, standardOutput, standardError])
            throw .launchFailed(error.localizedDescription)
        }
        children.insert(process.processIdentifier)
        if !process.isRunning { children.removeIfExited(process.processIdentifier) }
        try? standardOutput.fileHandleForWriting.close()
        try? standardError.fileHandleForWriting.close()
        try? standardInput.fileHandleForReading.close()
    }

    func send(_ message: Data, expectingResponseTo id: Int?) async throws -> Data? {
        guard !isClosed else { throw McpTestError.closed }
        let handle = standardInput.fileHandleForWriting
        let payload = message + Data([0x0A])
        let write = Task { await Self.write(payload, to: handle) }
        pendingWrite = write
        let isWritten = await write.value
        pendingWrite = nil
        if !isWritten, !isClosed { await collector.waitForErrorEnd() }
        guard isWritten, !isClosed else { throw collector.failure ?? McpTestError.closed }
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

    private static func write(_ data: Data, to handle: FileHandle) async -> Bool {
        await withCheckedContinuation { continuation in
            writeQueue.async { continuation.resume(returning: (try? handle.write(contentsOf: data)) != nil) }
        }
    }

    private func shutDown() async {
        var isWriteBlocked = false
        if let pendingWrite {
            await terminateThenKill()
            isWriteBlocked = await !BoundedWait.finishes(within: Self.terminateWait) { _ = await pendingWrite.value }
        }
        if !isWriteBlocked { try? standardInput.fileHandleForWriting.close() }
        collector.finishOutput()
        if await !waitForExit(Self.politeExitWait) { await terminateThenKill() }
        standardOutput.fileHandleForReading.readabilityHandler = nil
        standardError.fileHandleForReading.readabilityHandler = nil
        try? standardOutput.fileHandleForReading.close()
        try? standardError.fileHandleForReading.close()
        children.removeIfExited(process.processIdentifier)
    }

    private func terminateThenKill() async {
        let identifier = process.processIdentifier
        guard ProcessGroup.isAlive(identifier) else { return }
        ProcessGroup.signal(identifier, SIGTERM)
        if await !waitForExit(Self.terminateWait) {
            ProcessGroup.signal(identifier, SIGKILL)
            _ = await waitForExit(Self.terminateWait)
        }
    }

    private func waitForExit(_ limit: Duration) async -> Bool {
        let deadline = ContinuousClock.now + limit
        while process.isRunning || ProcessGroup.isAlive(process.processIdentifier) {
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
