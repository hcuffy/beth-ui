import Foundation
import Testing

@testable import BethCore

struct ClaudeLocatorSearchTests {
    private func locator(
        executables: Set<String>, pathDirectories: [String], directories: [String: [String]] = [:]
    ) -> ClaudeLocator {
        var configuration = ClaudeLocatorConfiguration()
        configuration.homeDirectory = "/Users/example"
        configuration.pathDirectories = pathDirectories
        configuration.isExecutable = { executables.contains($0) }
        configuration.listDirectory = { directories[$0] ?? [] }
        return ClaudeLocator(configuration: configuration)
    }

    @Test func pathDirectoriesWinOverFixedDirectories() {
        let found = locator(
            executables: ["/opt/homebrew/bin/claude", "/Users/example/custom/bin/claude"], pathDirectories: ["/Users/example/custom/bin"]
        ).locate()
        #expect(found?.executable == "/Users/example/custom/bin/claude")
        #expect(found?.searchPath.hasPrefix("/Users/example/custom/bin:") == true)
    }

    @Test func fixedDirectoriesAreTheFallback() {
        #expect(locator(executables: ["/usr/local/bin/claude"], pathDirectories: ["/other"]).locate()?.executable == "/usr/local/bin/claude")
        #expect(
            locator(executables: ["/Users/example/.claude/local/claude"], pathDirectories: []).locate()?.executable
                == "/Users/example/.claude/local/claude")
        #expect(locator(executables: ["/Users/example/.volta/bin/claude"], pathDirectories: []).locate() != nil)
    }

    @Test func nvmVersionsAreSearchedNewestFirst() {
        let root = "/Users/example/.nvm/versions/node"
        let both: Set<String> = [root + "/v18.2.0/bin/claude", root + "/v20.10.0/bin/claude"]
        let found = locator(executables: both, pathDirectories: [], directories: [root: ["v18.2.0", "v20.10.0"]]).locate()
        #expect(found?.executable == root + "/v20.10.0/bin/claude")
    }

    @Test func missingBinaryGivesNil() {
        #expect(locator(executables: [], pathDirectories: ["/a", "/b"]).locate() == nil)
    }

    @Test func searchPathHasNoDuplicates() {
        let found = locator(executables: ["/usr/local/bin/claude"], pathDirectories: ["/usr/local/bin", "/usr/local/bin"]).locate()
        let parts = found?.searchPath.split(separator: ":").map(String.init) ?? []
        #expect(Set(parts).count == parts.count)
    }

    @Test func fixedSourceKeepsTheGivenExecutable() async {
        #expect(await ClaudeExecutableSource.fixed("/fake/claude").location()?.executable == "/fake/claude")
        #expect(await ClaudeExecutableSource.fixed(nil).location() == nil)
    }
}
