import Foundation
import Testing

@testable import BethCore

struct McpAuthHttpClientTests {
    private func client() -> McpAuthHttpClient {
        McpAuthHttpClient {
            let configuration = HardenedSession.configuration()
            configuration.protocolClasses = [StubProtocol.self]
            return configuration
        }
    }

    @Test func returnsStatusAndBody() async throws {
        StubProtocol.register(host: "ok.auth.example.com") { _ in StubExchange(status: 200, headers: [:], body: "{}") }
        let response = try await client().send(URLRequest(url: McpAuthFixtures.url("https://ok.auth.example.com/x")))
        #expect(response.status == 200)
        #expect(response.body == Data("{}".utf8))
    }

    @Test func refusesBodiesOverSixtyFourKilobytes() async {
        StubProtocol.register(host: "big.auth.example.com") { _ in
            StubExchange(status: 200, headers: [:], body: String(repeating: "a", count: 64 * 1024 + 1))
        }
        await #expect(throws: McpAuthError.responseTooLarge) {
            try await client().send(URLRequest(url: McpAuthFixtures.url("https://big.auth.example.com/x")))
        }
    }

    @Test func refusesADeclaredContentLengthOverSixtyFourKilobytes() async {
        StubProtocol.register(host: "declared.auth.example.com") { _ in
            StubExchange(status: 200, headers: ["Content-Length": String(64 * 1024 + 1)], body: "{}")
        }
        await #expect(throws: McpAuthError.responseTooLarge) {
            try await client().send(URLRequest(url: McpAuthFixtures.url("https://declared.auth.example.com/x")))
        }
    }

    @Test func refusesInsecureAddresses() async {
        await #expect(throws: McpAuthError.insecureUrl("request")) {
            try await client().send(URLRequest(url: McpAuthFixtures.url("http://remote.example.com/x")))
        }
    }
}
