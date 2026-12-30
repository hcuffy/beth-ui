import Foundation

public struct AIResolveSummary: Sendable, Equatable {
    public let files: [String]
    public let chunkCount: Int
    public let lineCount: Int

    public var message: String {
        let list = files.map { "• \($0)" }.joined(separator: "\n")
        return "These files will be sent to Claude through your Claude Code login:\n\(list)\n\n"
            + "\(Self.counted(chunkCount, "conflict")), \(Self.counted(lineCount, "line")) of code in total."
    }

    private static func counted(_ count: Int, _ noun: String) -> String {
        "\(count) \(noun)\(count == 1 ? "" : "s")"
    }
}

public enum AIResolveGuard {
    public static func check(path: String, inputs: [AIChunkInput]) -> Result<AIResolveSummary, AIResolveRefusal> {
        if SecretDetector.isSecretLikePath(path) {
            return .failure(AIResolveRefusal(message: "AI resolve is blocked for \(path): the file name looks like a secrets file."))
        }
        var lineCount = 0
        for input in inputs {
            let parts = [input.base, input.ours, input.theirs, input.before, input.after]
            lineCount += parts.reduce(0) { $0 + $1.count }
            if parts.contains(where: { SecretDetector.containsSecretLikeValue($0.joined(separator: "\n")) }) {
                return .failure(AIResolveRefusal(message: "AI resolve is blocked for \(path): it looks like it contains a secret."))
            }
        }
        return .success(AIResolveSummary(files: [path], chunkCount: inputs.count, lineCount: lineCount))
    }
}

public struct AIResolveRefusal: Error, Sendable, Equatable {
    public let message: String
}
