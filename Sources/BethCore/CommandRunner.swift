import Foundation

public struct CommandRequest: Sendable, Equatable {
    public let executable: String
    public let arguments: [String]
    public let workingDirectory: String?
    public var environmentOverrides: [String: String] = [:]
    public var standardInput: String?

    public init(executable: String, arguments: [String], workingDirectory: String? = nil) {
        self.executable = executable
        self.arguments = arguments
        self.workingDirectory = workingDirectory
    }
}

public struct CommandResult: Sendable, Equatable {
    public let standardOutput: String
    public let standardError: String
    public let exitCode: Int32
    public private(set) var standardOutputData: Data

    public init(standardOutput: String, standardError: String = "", exitCode: Int32 = 0) {
        self.standardOutput = standardOutput
        self.standardError = standardError
        self.exitCode = exitCode
        standardOutputData = Data(standardOutput.utf8)
    }

    public init(standardOutputData: Data, standardError: String, exitCode: Int32) {
        self.init(standardOutput: String(decoding: standardOutputData, as: UTF8.self), standardError: standardError, exitCode: exitCode)
        self.standardOutputData = standardOutputData
    }
}

public enum CommandRunnerError: Error, Sendable, Equatable {
    case timedOut
    case launchFailed(String)
    case outputTooLarge
}

public protocol CommandRunner: Sendable {
    func run(_ request: CommandRequest) async throws -> CommandResult
}
