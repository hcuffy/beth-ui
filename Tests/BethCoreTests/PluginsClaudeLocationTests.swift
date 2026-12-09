import Foundation
import Testing

@testable import BethCore

struct PluginsClaudeLocationTests {
    private func configuration(executables: Set<String>, directories: [String: [String]] = [:]) -> ClaudeLocatorConfiguration {
        var configuration = ClaudeLocatorConfiguration()
        configuration.homeDirectory = "/Users/example"
        configuration.pathDirectories = ["/Users/example/custom/bin"]
        configuration.isExecutable = { executables.contains($0) }
        configuration.listDirectory = { directories[$0] ?? [] }
        return configuration
    }

    @Test func findsClaudeInAVersionManagerDirectory() async {
        let root = "/Users/example/.nvm/versions/node"
        let location = await ClaudeLocation.locate(
            configuration: configuration(executables: [root + "/v22.1.0/bin/claude"], directories: [root: ["v20.0.0", "v22.1.0"]]))
        #expect(location?.executable == root + "/v22.1.0/bin/claude")
        #expect(location?.searchPath.contains(root + "/v22.1.0/bin") == true)
    }

    @Test func prefersTheSearchPathDirectoryAndReturnsNilWhenMissing() async {
        let found = await ClaudeLocation.locate(
            configuration: configuration(executables: ["/Users/example/custom/bin/claude", "/opt/homebrew/bin/claude"]))
        #expect(found?.executable == "/Users/example/custom/bin/claude")
        #expect(await ClaudeLocation.locate(configuration: configuration(executables: [])) == nil)
    }
}
