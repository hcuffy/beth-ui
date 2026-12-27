import Foundation
import Testing

@testable import BethCore

struct McpCommandRiskTests {
    @Test(arguments: [
        "NODE_OPTIONS", "DYLD_INSERT_LIBRARIES", "PYTHONSTARTUP", "BASH_ENV", "npm_config_script_shell", "NPM_CONFIG_PREFIX",
    ])
    func dangerousEnvironmentNamesWarn(name: String) {
        #expect(McpCommandRisk.warnings(command: "server", arguments: [], environmentNames: [name]).count == 1)
    }

    @Test(arguments: [
        ["node", "-e", "x"], ["/usr/bin/python3", "-c", "x"], ["sh", "-lc", "x"], ["env", "perl", "-e", "x"], ["node", "--eval=x"],
    ])
    func inlineCodeFlagsWarn(tokens: [String]) {
        #expect(!McpCommandRisk.warnings(command: tokens[0], arguments: Array(tokens.dropFirst()), environmentNames: []).isEmpty)
    }

    @Test(arguments: [["docker", "run", "-e", "NAME"], ["node", "server.js", "--config", "a"], ["npx", "-y", "package"]])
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
