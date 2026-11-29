import Foundation
import Testing

@testable import BethCore

struct McpSupportTests {
    @Test func commandLineQuotesOnlyWhenNeeded() {
        #expect(McpCommandLine.display(command: "npx", arguments: ["-y", "pkg@1.0"]) == "npx -y pkg@1.0")
        #expect(McpCommandLine.display(command: "/bin/echo", arguments: ["a b", "it's", ""]) == "/bin/echo 'a b' 'it'\\''s' ''")
        #expect(McpCommandLine.display(command: "sh", arguments: ["$(rm)"]) == "sh '$(rm)'")
    }

    @Test func resolverFindsExecutablesOnlyInGivenDirectories() throws {
        let directory = NSTemporaryDirectory() + "beth-tests-\(UUID().uuidString)"
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let tool = directory + "/example-tool"
        try "#!/bin/sh\n".write(toFile: tool, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: tool)
        try "data".write(toFile: directory + "/plain", atomically: true, encoding: .utf8)
        let resolver = ExecutableResolver(searchDirectories: [directory])
        #expect(resolver.resolve("example-tool") == tool)
        #expect(resolver.resolve(tool) == tool)
        #expect(resolver.resolve("plain") == nil)
        #expect(resolver.resolve("missing") == nil)
        #expect(resolver.resolve("../example-tool") == nil)
    }

    @Test func redirectsStayOnTheSameHostWithoutDowngrade() throws {
        func url(_ text: String) throws -> URL { try #require(URL(string: text)) }
        #expect(RedirectPolicy.allows(from: try url("https://api.example.com/a"), to: try url("https://api.example.com/b")))
        #expect(!RedirectPolicy.allows(from: try url("https://api.example.com/a"), to: try url("https://evil.example.net/b")))
        #expect(!RedirectPolicy.allows(from: try url("https://api.example.com/a"), to: try url("http://api.example.com/b")))
        #expect(RedirectPolicy.allows(from: try url("http://localhost:1/a"), to: try url("https://localhost:1/b")))
        #expect(!RedirectPolicy.allows(from: try url("http://localhost:1/a"), to: try url("https://localhost:2/b")))
    }

    @Test func serviceRequestCarriesTheAuthHeader() throws {
        let bearer = CustomServiceConfig(baseUrl: "https://api.example.com/v1", authStyle: .bearer, tokenReference: "r")
        let request = try #require(CustomServiceRequestBuilder.build(config: bearer, token: "example-token"))
        #expect(request.httpMethod == "GET")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer example-token")
        #expect(request.timeoutInterval == 10)
        let custom = CustomServiceConfig(baseUrl: "https://api.example.com", authStyle: .header(name: "X-Api-Key"), tokenReference: "r")
        let customRequest = try #require(CustomServiceRequestBuilder.build(config: custom, token: "example-token"))
        #expect(customRequest.value(forHTTPHeaderField: "X-Api-Key") == "example-token")
        #expect(customRequest.value(forHTTPHeaderField: "Authorization") == nil)
    }

    @Test func hardenedConfigurationDisablesCookiesAndCache() {
        let configuration = HardenedSession.configuration()
        #expect(configuration.httpCookieStorage == nil)
        #expect(configuration.urlCache == nil)
        #expect(!configuration.httpShouldSetCookies)
        #expect(configuration.timeoutIntervalForRequest == 10)
    }

    @Test func statusTextCoversCommonCodes() {
        #expect(HttpStatusText.text(for: 200) == "OK")
        #expect(HttpStatusText.text(for: 401) == "Unauthorized")
    }
}
