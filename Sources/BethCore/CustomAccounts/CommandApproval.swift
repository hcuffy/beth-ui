import CryptoKit
import Foundation

struct CommandApproval {
    let prompt: String
    let hash: String

    private struct Canonical: Encodable {
        var command: String
        var arguments: [CustomArgument]
        var environment: [CustomEntry]
    }

    init?(account: CustomAccount) {
        guard case .mcp(let config) = account.kind, case .stdio(let command, let arguments, let environment) = config.transport else {
            return nil
        }
        let sorted = environment.sorted { $0.name < $1.name }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(Canonical(command: command, arguments: arguments, environment: sorted)) else { return nil }
        hash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        let line = McpCommandLine.display(command: command, arguments: arguments)
        let names = sorted.map { ControlCharacterSanitizer.singleLine($0.name) }.joined(separator: ", ")
        prompt = names.isEmpty ? line : "\(line)\nEnvironment variables: \(names)"
    }
}
