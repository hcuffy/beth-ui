import BethCore
import Foundation

let result = HelperCLI.run(
    arguments: Array(CommandLine.arguments.dropFirst()), socketPath: BethSupportPaths().helperSocket, waiting: HelperCLI.startupWaitSeconds)

func write(_ lines: [String], to handle: FileHandle) {
    guard !lines.isEmpty else { return }
    handle.write(Data((lines.joined(separator: "\n") + "\n").utf8))
}

write(result.standardOutput, to: .standardOutput)
write(result.standardError, to: .standardError)
exit(result.exitCode)
