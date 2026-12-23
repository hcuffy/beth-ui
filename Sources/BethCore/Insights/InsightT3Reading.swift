import Foundation

protocol InsightT3Reading: Sendable {
    func read(_ request: InsightT3ReadRequest) async -> InsightT3ReadResult
}

struct InsightT3InProcessReader: InsightT3Reading {
    func read(_ request: InsightT3ReadRequest) async -> InsightT3ReadResult {
        InsightT3SessionReader().read(request)
    }
}

struct InsightT3OutOfProcessReader: InsightT3Reading {
    static let defaultTimeout: TimeInterval = 20

    let executable: String?
    let runner: any CommandRunner

    static func live() -> InsightT3OutOfProcessReader {
        InsightT3OutOfProcessReader(
            executable: InsightT3HelperLocator.locate(bundlePath: Bundle.main.bundlePath, executablePath: Bundle.main.executablePath),
            runner: ProcessCommandRunner(timeout: defaultTimeout))
    }

    func read(_ request: InsightT3ReadRequest) async -> InsightT3ReadResult {
        guard let executable else { return InsightT3ReadResult(outcome: .failed) }
        let command = CommandRequest(
            executable: executable, arguments: [InsightT3ReaderCommand.name] + request.commandArguments, workingDirectory: "/")
        do {
            let output = try await runner.run(command)
            guard output.exitCode == 0 else { return InsightT3ReadResult(outcome: .failed) }
            return InsightT3WireResult.parse(output.standardOutput)
        } catch is CancellationError {
            return InsightT3ReadResult(outcome: .cancelled)
        } catch CommandRunnerError.timedOut {
            return InsightT3ReadResult(outcome: .timedOut)
        } catch {
            return InsightT3ReadResult(outcome: .failed)
        }
    }
}

enum InsightT3HelperLocator {
    static let developmentExecutableName = "BethCLI"

    static func locate(bundlePath: String, executablePath: String?, fileManager: FileManager = .default) -> String? {
        if let bundled = HelperInstaller.bundledBinary(bundlePath: bundlePath, fileManager: fileManager) { return bundled }
        guard let executablePath else { return nil }
        let sibling = (executablePath as NSString).deletingLastPathComponent + "/" + developmentExecutableName
        return fileManager.isExecutableFile(atPath: sibling) ? sibling : nil
    }
}
