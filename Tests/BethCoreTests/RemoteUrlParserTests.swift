import BethCore
import Testing

struct RemoteUrlParserTests {
    @Test(arguments: [
        ("https://GitLab.Example.com/group/sub/repo.git", "gitlab.example.com", "group/sub/repo"),
        ("git@example.com:example/app.git", "example.com", "example/app"),
        ("ssh://git@host.example.com:22/group/repo.git", "host.example.com", "group/repo"),
        ("https://github.com/example/app", "github.com", "example/app"),
        ("https://github.com/example/app/", "github.com", "example/app"),
    ])
    func parsesRemote(text: String, host: String, path: String) {
        #expect(RemoteUrlParser.parse(text) == RemoteRepository(host: host, path: path))
    }

    @Test(arguments: [
        "https://user:test-token@example.com/example/app.git",
        "https://test-token@example.com/example/app.git",
        "ssh://git:secret@host.example.com/group/repo.git",
        "user:pass@host.example.com:group/repo.git",
        "",
        "not a url",
        "file:///tmp/repo",
        "https://github.com/onlyone",
    ])
    func rejectsRemote(text: String) {
        #expect(RemoteUrlParser.parse(text) == nil)
    }

    @Test func matchesConfiguredSources() {
        let configuration = RemoteSourceConfiguration(githubBaseUrl: "https://github.com", gitlabBaseUrl: "https://gitlab.example.com")
        #expect(RemoteSourceMatcher.source(for: RemoteRepository(host: "github.com", path: "a/b"), configuration: configuration) == .github)
        #expect(RemoteSourceMatcher.source(for: RemoteRepository(host: "gitlab.example.com", path: "a/b"), configuration: configuration) == .gitlab)
        #expect(RemoteSourceMatcher.source(for: RemoteRepository(host: "other.example.com", path: "a/b"), configuration: configuration) == nil)
    }

    @Test func matchesEnterpriseHost() {
        let configuration = RemoteSourceConfiguration(githubBaseUrl: "https://ghe.example.com")
        #expect(RemoteSourceMatcher.source(for: RemoteRepository(host: "ghe.example.com", path: "a/b"), configuration: configuration) == .github)
        #expect(RemoteSourceMatcher.source(for: RemoteRepository(host: "github.com", path: "a/b"), configuration: configuration) == nil)
    }
}
