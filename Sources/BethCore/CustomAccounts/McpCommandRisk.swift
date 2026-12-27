import Foundation

public enum McpCommandRisk {
    private static let dangerousNames: Set<String> = ["NODE_OPTIONS", "PYTHONSTARTUP", "BASH_ENV"]
    private static let dangerousPrefixes = ["DYLD_", "NPM_CONFIG_"]
    private static let shells: Set<String> = ["sh", "bash", "zsh", "dash", "ksh", "fish"]
    private static let interpreters: Set<String> = ["node", "nodejs", "deno", "bun", "ruby", "perl", "php", "osascript"]

    public static func warnings(command: String, arguments: [String], environmentNames: [String]) -> [String] {
        let names = environmentNames.filter(isDangerous).map { "\($0) can make the program load other code." }
        let flags = inlineCodeFlags([command] + arguments).map { "\($0) runs code written directly in the arguments." }
        return names + flags
    }

    private static func isDangerous(_ name: String) -> Bool {
        let upper = name.uppercased()
        return dangerousNames.contains(upper) || dangerousPrefixes.contains { upper.hasPrefix($0) }
    }

    private static func inlineCodeFlags(_ tokens: [String]) -> [String] {
        guard let start = tokens.firstIndex(where: isInterpreter) else { return [] }
        return tokens.dropFirst(start + 1).filter(isInlineCodeFlag)
    }

    private static func isInterpreter(_ token: String) -> Bool {
        let name = URL(fileURLWithPath: token).lastPathComponent.lowercased()
        return shells.contains(name) || interpreters.contains(name) || name.hasPrefix("python")
    }

    private static func isInlineCodeFlag(_ token: String) -> Bool {
        if ["--eval", "--print", "-p"].contains(token) || token.hasPrefix("--eval=") { return true }
        return token.wholeMatch(of: /-[A-Za-z]{0,3}[ce]/) != nil
    }
}
