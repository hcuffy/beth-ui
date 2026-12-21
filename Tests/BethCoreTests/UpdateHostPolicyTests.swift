import Foundation
import Testing

@testable import BethCore

struct UpdateHostPolicyTests {
    @Test func allowsGitHubHostsOverHttps() throws {
        for text in [
            "https://api.github.com/repos/example/beth/releases", "https://github.com/example/beth/releases/download/v1.0.0/Beth-1.0.0.dmg",
            "https://objects.githubusercontent.com/abc", "https://release-assets.githubusercontent.com/abc",
        ] {
            #expect(UpdateHostPolicy.allows(try #require(URL(string: text))), "\(text)")
        }
    }

    @Test func refusesOtherHostsSchemesAndTricks() throws {
        for text in [
            "http://github.com/x", "https://example.com/x", "https://github.com.example.com/x",
            "https://github.com:8443/x", "ftp://github.com/x", "https://evilgithub.com/x",
        ] {
            #expect(!UpdateHostPolicy.allows(try #require(URL(string: text))), "\(text)")
        }
    }

    @Test func refusesAddressesWithCredentials() throws {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "github.com"
        components.user = "someone"
        components.path = "/x"
        #expect(!UpdateHostPolicy.allows(try #require(components.url)))
    }
}
