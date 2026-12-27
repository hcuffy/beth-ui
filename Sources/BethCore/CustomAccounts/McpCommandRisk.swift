import Foundation

public enum McpCommandRisk {
    private static let dangerousNames: Set<String> = [
        "NODE_OPTIONS", "NODE_PATH", "PYTHONSTARTUP", "PYTHONPATH", "RUBYOPT", "PERL5OPT", "BASH_ENV", "ZDOTDIR", "PATH", "GIT_SSH_COMMAND",
    ]
    private static let dangerousPrefixes = ["DYLD_", "NPM_CONFIG_"]
    private static let shells: Set<String> = ["sh", "bash", "zsh", "dash", "ksh", "fish"]
    private static let javaScriptFlags: Set<String> = ["-e", "-p", "-pe", "-r", "--eval", "--print", "--require", "--import"]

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
        for (index, token) in tokens.enumerated() {
            let name = URL(fileURLWithPath: token).lastPathComponent.lowercased()
            if let isFlag = inlineCodeRule(for: name) { return tokens.dropFirst(index + 1).filter(isFlag) }
        }
        return []
    }

    private static func inlineCodeRule(for name: String) -> ((String) -> Bool)? {
        if shells.contains(name) { return { $0.wholeMatch(of: /-[A-Za-z]{0,3}c/) != nil } }
        if name.hasPrefix("python") { return { $0.prefixMatch(of: /-[bBdEhiIOPqsSuvx]*c/) != nil } }
        switch name {
        case "perl": return { $0.prefixMatch(of: /-[nplaswWX0]*[eE]/) != nil }
        case "ruby", "osascript": return { $0.prefixMatch(of: /-[nplaw]*e/) != nil }
        case "php": return { $0.hasPrefix("-r") }
        case "node", "nodejs", "bun": return { javaScriptFlags.contains(flagName($0)) }
        case "deno": return { $0 == "eval" || javaScriptFlags.contains(flagName($0)) }
        case "npx", "npm": return { $0 == "-c" || flagName($0) == "--call" }
        default: return nil
        }
    }

    private static func flagName(_ token: String) -> String {
        String(token.prefix { $0 != "=" })
    }
}
