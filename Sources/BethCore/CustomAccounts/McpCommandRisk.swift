import Foundation

public enum McpCommandRisk {
    private static let dangerousNames: Set<String> = [
        "NODE_OPTIONS", "NODE_PATH", "PYTHONSTARTUP", "PYTHONPATH", "RUBYOPT", "PERL5OPT", "BASH_ENV", "ZDOTDIR", "PATH", "GIT_SSH_COMMAND",
        "LD_PRELOAD", "LD_LIBRARY_PATH", "PYTHONHOME", "PERL5LIB", "RUBYLIB", "JAVA_TOOL_OPTIONS", "_JAVA_OPTIONS", "ENV",
    ]
    private static let dangerousPrefixes = ["DYLD_", "NPM_CONFIG_"]
    private static let shells: Set<String> = ["sh", "bash", "zsh", "dash", "ksh", "fish"]
    private static let subcommands: [String: Set<String>] = ["deno": ["eval"], "npm": ["exec", "x"]]
    private static let javaScriptFlags: Set<String> = [
        "-e", "-p", "-pe", "-r", "--eval", "--print", "--require", "--import", "--loader", "--experimental-loader",
    ]
    private static let javaScriptValueFlags = javaScriptFlags.union([
        "-C", "--conditions", "--env-file", "--env-file-if-exists", "--input-type", "--title",
    ])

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
        tokens.indices.flatMap { index in
            let name = URL(fileURLWithPath: tokens[index]).lastPathComponent.lowercased()
            guard let isFlag = inlineCodeRule(for: name) else { return [String]() }
            return options(of: name, in: tokens.dropFirst(index + 1)).filter(isFlag)
        }
    }

    private static func options(of name: String, in tokens: ArraySlice<String>) -> [String] {
        var options: [String] = []
        var previous = ""
        for token in tokens {
            let isValue = isNode(name) && javaScriptValueFlags.contains(previous)
            let followsFlag = isOption(previous, of: name) && !previous.contains("=")
            let isScript = !isOption(token, of: name) && (!followsFlag || token.wholeMatch(of: scriptName) != nil)
            if !isValue && (token == "--" || (isScript && !(subcommands[name]?.contains(token) ?? false))) { break }
            if name.hasPrefix("python") && token == "-m" { break }
            if !isValue { options.append(token) }
            previous = token
        }
        return options
    }

    private static var scriptName: Regex<(Substring, Substring)> { /.*\.(js|mjs|cjs|ts|mts|py|rb|pl|php|sh)/ }

    private static func isOption(_ token: String, of name: String) -> Bool {
        token.hasPrefix("-") || shells.contains(name) && token.hasPrefix("+")
    }

    private static func isNode(_ name: String) -> Bool { ["node", "nodejs", "bun"].contains(name) }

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
