import Foundation

public struct HelperCLIResult: Equatable, Sendable {
    public var standardOutput: [String]
    public var standardError: [String]
    public var exitCode: Int32

    public static let success: Int32 = 0
    public static let failure: Int32 = 1
    public static let notRunning: Int32 = 2
}

public enum HelperCLI {
    public static let startupWaitSeconds: TimeInterval = 5
    public static let notRunningMessage = "Beth is not running. Open Beth first."

    public static let usage = [
        "Usage: beth <command> [arguments]",
        "",
        "Commands:",
        "  agents               List the running Claude Code agents.",
        "  tasks                List your tasks.",
        "  start <ID>           Open Beth's Start task sheet for a task.",
        "  jump <name>          Jump to the agent whose title or project matches.",
        "  timer                Show the running timer.",
        "  timer start <ID>     Start a timer for a task.",
        "  timer stop           Stop the running timer.",
        "  slack                List unread Slack messages and mentions.",
        "  open <project>       Open a terminal in a project.",
        "  help                 Show this text.",
        "",
        "Exit codes: 0 done, 1 error, 2 Beth is not running.",
    ]

    public static func request(from arguments: [String]) -> HelperRequest? {
        guard let command = arguments.first else { return nil }
        var rest = Array(arguments.dropFirst())
        if command == "jump" || command == "open", rest.count > 1 { rest = [rest.joined(separator: " ")] }
        return HelperRequest(command: command, arguments: rest)
    }

    public static func run(arguments: [String], socketPath: String, waiting: TimeInterval = 0) -> HelperCLIResult {
        if arguments.isEmpty || ["help", "-h", "--help"].contains(arguments[0]) {
            return HelperCLIResult(standardOutput: usage, standardError: [], exitCode: HelperCLIResult.success)
        }
        guard let request = request(from: arguments) else { return failure("Missing command. Run beth help.") }
        do {
            _ = try HelperCommand.parse(request)
        } catch {
            return failure(error.message)
        }
        let data: Data
        do {
            data = try HelperCodec.encode(request)
        } catch {
            return failure(error.message)
        }
        return exchange(data, socketPath: socketPath, waiting: waiting)
    }

    private static func exchange(_ data: Data, socketPath: String, waiting: TimeInterval) -> HelperCLIResult {
        let reply: Data
        do {
            reply = try HelperSocketClient.send(data, socketPath: socketPath, waiting: waiting)
        } catch HelperClientError.notRunning {
            return HelperCLIResult(standardOutput: [], standardError: [notRunningMessage], exitCode: HelperCLIResult.notRunning)
        } catch {
            return failure("Could not talk to Beth.")
        }
        guard let response = HelperCodec.decodeResponse(reply) else { return failure("Beth sent an answer the beth command does not understand.") }
        guard response.ok else { return failure(response.error ?? "Beth reported an error.", output: response.lines ?? []) }
        return HelperCLIResult(standardOutput: response.lines ?? [], standardError: [], exitCode: HelperCLIResult.success)
    }

    private static func failure(_ message: String, output: [String] = []) -> HelperCLIResult {
        HelperCLIResult(standardOutput: output, standardError: [message], exitCode: HelperCLIResult.failure)
    }
}
