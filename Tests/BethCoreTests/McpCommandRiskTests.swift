import Foundation
import Testing

@testable import BethCore

struct McpCommandRiskTests {
    @Test(arguments: [
        "NODE_OPTIONS", "PYTHONPATH", "RUBYOPT", "PERL5OPT", "NODE_PATH", "PATH", "ZDOTDIR", "GIT_SSH_COMMAND", "DYLD_INSERT_LIBRARIES",
        "PYTHONSTARTUP", "BASH_ENV",
        "LD_PRELOAD", "LD_LIBRARY_PATH", "PYTHONHOME", "PERL5LIB", "RUBYLIB", "JAVA_TOOL_OPTIONS", "_JAVA_OPTIONS",
        "ENV", "npm_config_script_shell", "NPM_CONFIG_PREFIX",
    ])
    func dangerousEnvironmentNamesWarn(name: String) {
        #expect(McpCommandRisk.warnings(command: "server", arguments: [], environmentNames: [name]).count == 1)
    }

    @Test(arguments: [
        ["node", "-e", "x"], ["/usr/bin/python3", "-c", "x"], ["sh", "-lc", "x"], ["env", "perl", "-e", "x"], ["node", "--eval=x"],
        ["npx", "node", "-e", "x"], ["node", "--loader", "./x.js", "-e", "x"], ["node", "--env-file", "a.sh", "-e", "x"],
        ["node", "-C", "dev", "-e", "x"], ["bash", "+x", "-c", "x"], ["bash", "+o", "posix", "-c", "x"], ["npm", "exec", "--", "node", "-e", "x"],
        ["node", "--require", "./a.js", "-e", "x"],
        ["python3", "-cimport os"], ["perl", "-eprint 1"], ["php", "-r", "x"], ["deno", "eval", "x"], ["npx", "-c", "x"],
        ["node", "-r", "./x.js"], ["node", "--require=./x.js"], ["node", "--import", "./x.js"],
    ])
    func inlineCodeFlagsWarn(tokens: [String]) {
        #expect(!McpCommandRisk.warnings(command: tokens[0], arguments: Array(tokens.dropFirst()), environmentNames: []).isEmpty)
    }

    @Test(arguments: [
        ["docker", "run", "-e", "NAME"], ["node", "server.js", "--config", "a"], ["npx", "-y", "package"], ["perl", "-MData::Dumper", "a.pl"],
        ["python3", "-m", "server"], ["node", "server.js", "-p", "3000"], ["node", "--inspect", "server.js", "-p", "3000"],
        ["node", "server", "-p", "3000"], ["python3", "-m", "server", "-c", "x"], ["python3", "server.py", "-c", "x"],
        ["npm", "exec", "package", "-c", "x"],
    ])
    func ordinaryCommandsDoNotWarn(tokens: [String]) {
        let warnings = McpCommandRisk.warnings(command: tokens[0], arguments: Array(tokens.dropFirst()), environmentNames: ["HOME"])
        #expect(warnings.isEmpty)
    }

    @Test func theApprovalShowsPlainValuesMasksSecretsAndRevealsThemOnRequest() throws {
        let configuration = CustomMcpConfig(
            isEnabled: true,
            transport: .stdio(
                command: "node", arguments: [.plain("a\nb.js"), .secret(reference: "argument")],
                environment: [
                    CustomEntry(name: "MODE", value: .plain(value: "test")),
                    CustomEntry(name: "NODE_OPTIONS", value: .secret(reference: "option")),
                ]))
        let account = CustomAccount(id: UUID(), name: "Local", kind: .mcp(configuration))
        let masked = try #require(CommandApproval(account: account))
        #expect(masked.prompt.contains("MODE=test"))
        #expect(masked.prompt.contains("NODE_OPTIONS=\(McpSecretClassifier.maskedPreview)"))
        #expect(masked.prompt.hasPrefix("Warning: NODE_OPTIONS"))
        #expect(!masked.prompt.contains("hidden-argument"))
        let revealed = try #require(CommandApproval(account: account) { "hidden-\($0)" })
        #expect(revealed.prompt.contains("hidden-argument"))
        #expect(revealed.prompt.contains("NODE_OPTIONS=hidden-option"))
        #expect(revealed.hash == masked.hash)
    }
}
