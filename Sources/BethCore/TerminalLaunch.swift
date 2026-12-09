import Foundation

public struct TerminalLaunchCommand: Sendable, Equatable {
    public let script: String
    public let arguments: [String]
}

public enum TerminalLaunchError: Error, Equatable {
    case invalidModelId(String)
    case invalidPrompt

    public var message: String {
        switch self {
        case .invalidModelId(let modelId):
            "\"\(modelId)\" is not a valid model ID. Use letters, digits and . _ : [ ] - only, and do not start with -."
        case .invalidPrompt:
            "The prompt is empty or contains a null character."
        }
    }
}

public enum TerminalLaunch {
    public static let claudeScript = "claude --model \"$1\"; exec \"$SHELL\" -l"
    public static let claudePromptScript = "claude --model \"$1\" -- \"$2\"; exec \"$SHELL\" -l"
    public static let claudePlanPromptScript = "claude --model \"$1\" --permission-mode plan -- \"$2\"; exec \"$SHELL\" -l"
    public static let claudeDefaultScript = "claude; exec \"$SHELL\" -l"
    public static let claudeDefaultPromptScript = "claude -- \"$1\"; exec \"$SHELL\" -l"
    public static let claudeDefaultPlanPromptScript = "claude --permission-mode plan -- \"$1\"; exec \"$SHELL\" -l"
    public static let scriptName = "beth"
    public static let fallbackShellPath = "/bin/zsh"
    private static let posixShellNames: Set<String> = ["sh", "bash", "zsh", "ksh", "dash"]

    public static func claude(modelId: String?) throws(TerminalLaunchError) -> TerminalLaunchCommand {
        let model = try validatedModelId(modelId)
        return TerminalLaunchCommand(script: model == nil ? claudeDefaultScript : claudeScript, arguments: modelArgument(model))
    }

    public static func claude(modelId: String?, prompt: String, isPlanMode: Bool = false) throws(TerminalLaunchError) -> TerminalLaunchCommand {
        let model = try validatedModelId(modelId)
        guard !prompt.isEmpty, !prompt.unicodeScalars.contains(where: { $0.value == 0 }) else {
            throw .invalidPrompt
        }
        let script =
            model == nil
            ? (isPlanMode ? claudeDefaultPlanPromptScript : claudeDefaultPromptScript)
            : (isPlanMode ? claudePlanPromptScript : claudePromptScript)
        return TerminalLaunchCommand(script: script, arguments: modelArgument(model) + [prompt])
    }

    private static func validatedModelId(_ modelId: String?) throws(TerminalLaunchError) -> String? {
        guard ClaudeModel.modelArguments(for: modelId) != nil else {
            throw .invalidModelId(modelId ?? "")
        }
        return modelId
    }

    private static func modelArgument(_ modelId: String?) -> [String] {
        modelId.map { [$0] } ?? []
    }

    public static func shellArguments(for command: TerminalLaunchCommand?) -> [String] {
        guard let command else {
            return ["-l"]
        }
        return ["-l", "-i", "-c", command.script, scriptName] + command.arguments
    }

    public static func executable(for command: TerminalLaunchCommand?, environment: [String: String]) -> String {
        let login = loginShellPath(environment: environment)
        guard command != nil else {
            return login
        }
        return posixShellNames.contains(URL(fileURLWithPath: login).lastPathComponent) ? login : fallbackShellPath
    }

    public static func loginShellPath(environment: [String: String]) -> String {
        guard let shell = environment["SHELL"], !shell.isEmpty else {
            return fallbackShellPath
        }
        return shell
    }

    public static func prependingPath(_ directory: String, to path: String?) -> String {
        guard let path, !path.isEmpty else { return directory }
        let parts = path.split(separator: ":").map(String.init)
        return parts.first == directory ? path : ([directory] + parts.filter { $0 != directory }).joined(separator: ":")
    }

    public static func shellEnvironment(base: [String: String], helperDirectory: String? = nil) -> [String] {
        var merged = base
        if let helperDirectory { merged["PATH"] = prependingPath(helperDirectory, to: base["PATH"]) }
        merged["TERM"] = "xterm-256color"
        merged["COLORTERM"] = "truecolor"
        merged["BETH"] = "1"
        merged["SHELL"] = loginShellPath(environment: base)
        return merged.map { "\($0.key)=\($0.value)" }.sorted()
    }
}
