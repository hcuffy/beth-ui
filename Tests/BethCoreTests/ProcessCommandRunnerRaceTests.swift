import BethCore
import Foundation
import Testing

@Suite(.serialized)
struct ProcessCommandRunnerRaceTests {
    private func childProcessCount(named name: String) throws -> Int {
        let output = Pipe()
        let lookup = Process()
        lookup.executableURL = URL(fileURLWithPath: "/usr/bin/pgrep")
        lookup.arguments = ["-P", String(getpid()), "-x", name]
        lookup.standardOutput = output
        try lookup.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        lookup.waitUntilExit()
        return String(decoding: data, as: UTF8.self).split(whereSeparator: \.isNewline).count
    }

    private func pipeDescriptorCount() -> Int {
        (0..<1024).filter { descriptor in
            var info = stat()
            return fstat(Int32(descriptor), &info) == 0 && (info.st_mode & S_IFMT) == S_IFIFO
        }.count
    }

    @Test func cancelAndTimeoutRacesLeaveNoOrphansOrDescriptors() async throws {
        let baseline = pipeDescriptorCount()
        for _ in 0..<5 {
            await withTaskGroup(of: Void.self) { group in
                for index in 0..<100 {
                    group.addTask {
                        let task = Task {
                            try await ProcessCommandRunner(timeout: 0.05).run(CommandRequest(executable: "/usr/bin/yes", arguments: []))
                        }
                        if index % 2 == 0 {
                            try? await Task.sleep(for: .milliseconds(Int.random(in: 0...60)))
                            task.cancel()
                        }
                        _ = try? await task.value
                    }
                }
            }
        }
        try await Task.sleep(for: .seconds(3))
        #expect(try childProcessCount(named: "yes") == 0)
        var hasSettled = false
        for _ in 0..<600 where !hasSettled {
            hasSettled = pipeDescriptorCount() <= baseline + 5
            if !hasSettled { try await Task.sleep(for: .milliseconds(100)) }
        }
        #expect(hasSettled)
    }

    @Test func cancellationBeforeStartNeverLaunches() async {
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await ProcessCommandRunner(timeout: 5).run(CommandRequest(executable: "/usr/bin/yes", arguments: []))
        }
        let outcome = await task.result
        #expect(throws: CancellationError.self) { try outcome.get() }
    }
}
