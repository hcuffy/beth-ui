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

    init?(account: CustomAccount, reveal: (String) -> String? = { _ in nil }) {
        guard case .mcp(let config) = account.kind, case .stdio(let command, let arguments, let environment) = config.transport else {
            return nil
        }
        let sorted = environment.sorted { $0.name < $1.name }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(Canonical(command: command, arguments: arguments, environment: sorted)) else { return nil }
        hash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        let shownArguments = arguments.map { argument in
            switch argument {
            case .plain(let text): text
            case .secret(let reference): reveal(reference) ?? McpSecretClassifier.maskedPreview
            }
        }
        let values = sorted.map { entry in
            let value =
                switch entry.value {
                case .plain(let text): text
                case .secret(let reference): reveal(reference) ?? McpSecretClassifier.maskedPreview
                }
            return ControlCharacterSanitizer.singleLine("\(entry.name)=\(value)")
        }
        let warnings = McpCommandRisk.warnings(command: command, arguments: shownArguments, environmentNames: sorted.map(\.name))
        let line = McpCommandLine.display(command: command, arguments: shownArguments.map(ControlCharacterSanitizer.singleLine))
        let environmentLines = values.isEmpty ? [] : ["Environment variables:"] + values
        prompt = (warnings.map { ControlCharacterSanitizer.singleLine("Warning: \($0)") } + [line] + environmentLines).joined(separator: "\n")
    }
}
