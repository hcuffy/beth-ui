import BethCore
import Foundation

func write(_ lines: [String], to handle: FileHandle) {
    guard !lines.isEmpty else { return }
    handle.write(Data((lines.joined(separator: "\n") + "\n").utf8))
}

let arguments = Array(CommandLine.arguments.dropFirst())
let result =
    arguments.first == InsightT3ReaderCommand.name
    ? InsightT3ReaderCommand.run(arguments: Array(arguments.dropFirst()))
    : HelperCLI.run(arguments: arguments, socketPath: BethSupportPaths().helperSocket, waiting: HelperCLI.startupWaitSeconds)

write(result.standardOutput, to: .standardOutput)
write(result.standardError, to: .standardError)
exit(result.exitCode)
