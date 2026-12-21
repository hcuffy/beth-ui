import Testing

@testable import BethCore

struct AppVersionTests {
    @Test func parsesPlainAndPrefixedVersions() throws {
        let plain = try #require(AppVersion("0.1.0"))
        let tagged = try #require(AppVersion("v0.1.0-beta.5"))
        #expect(plain.description == "0.1.0")
        #expect(!plain.isPrerelease)
        #expect(tagged.description == "0.1.0-beta.5")
        #expect(tagged.isPrerelease)
    }

    @Test func rejectsMalformedText() {
        for text in ["", "1", "1.2", "1.2.3.4", "a.b.c", "1.2.3-", "1.2.3-beta..1", "1.2.3-be ta", "-1.2.3", "1.2.3 beta", "1.2.99999999999"] {
            #expect(AppVersion(text) == nil, "\(text)")
        }
    }

    @Test func ordersByNumbersNotText() throws {
        let versions = try ["0.1.0-beta.2", "0.1.0-beta.10", "0.1.0", "0.0.9", "0.1.1-beta.1", "0.1.0-alpha.1"].map { try #require(AppVersion($0)) }
        let sorted = versions.sorted().map(\.description)
        #expect(sorted == ["0.0.9", "0.1.0-alpha.1", "0.1.0-beta.2", "0.1.0-beta.10", "0.1.0", "0.1.1-beta.1"])
    }

    @Test func releaseBeatsItsOwnBetas() throws {
        let beta = try #require(AppVersion("1.0.0-beta.9"))
        let release = try #require(AppVersion("1.0.0"))
        #expect(beta < release)
        #expect(!(release < beta))
    }

    @Test func numericIdentifiersRankBelowTextAndShorterBelowLonger() throws {
        let numeric = try #require(AppVersion("1.0.0-1"))
        let text = try #require(AppVersion("1.0.0-beta"))
        let longer = try #require(AppVersion("1.0.0-beta.1"))
        #expect(numeric < text)
        #expect(text < longer)
    }
}
