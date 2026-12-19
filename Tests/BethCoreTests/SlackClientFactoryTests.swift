import Testing

@testable import BethCore

@MainActor
struct SlackClientFactoryTests {
    private func makeFactory(token: String?) throws -> (SlackClientFactory, InMemorySecretStore) {
        let secrets = InMemorySecretStore()
        if let token { try secrets.saveToken(token, for: .slack) }
        return (SlackClientFactory(secrets: secrets), secrets)
    }

    @Test func sameTokenReusesTheClientSoTheNameCacheSurvives() throws {
        let (factory, _) = try makeFactory(token: "test-token")
        let first = try #require(factory.directMessaging() as? SlackClient)
        let second = try #require(factory.directMessaging() as? SlackClient)
        let reader = try #require(factory.client() as? SlackClient)
        #expect(first === second)
        #expect(first === reader)
        #expect(first.users === second.users)
    }

    @Test func changedTokenCreatesANewClient() throws {
        let (factory, secrets) = try makeFactory(token: "test-token")
        let first = try #require(factory.directMessaging() as? SlackClient)
        try secrets.saveToken("other-test-token", for: .slack)
        let second = try #require(factory.directMessaging() as? SlackClient)
        #expect(first !== second)
        #expect(second.token == "other-test-token")
    }

    @Test func removedTokenYieldsNoClientAndReconnectingBuildsAFreshOne() throws {
        let (factory, secrets) = try makeFactory(token: "test-token")
        let first = try #require(factory.directMessaging() as? SlackClient)
        try secrets.deleteToken(for: .slack)
        #expect(factory.directMessaging() == nil)
        try secrets.saveToken("test-token", for: .slack)
        let second = try #require(factory.directMessaging() as? SlackClient)
        #expect(first !== second)
    }
}
