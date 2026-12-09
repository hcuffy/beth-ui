import Foundation
import Testing

@testable import BethCore

@MainActor
struct IgnoredProjectCountTests {
    private let repositories = ["/Users/example/app", "/Users/example/site", "/Users/example/tool"].map {
        GitRepository(path: $0, branches: [])
    }

    private func defaults() throws -> UserDefaults {
        try #require(UserDefaults(suiteName: "IgnoredProjectCountTests." + UUID().uuidString))
    }

    @Test func ignoredProjectsLeaveTheCount() throws {
        let ignored = IgnoredProjectSettings(userDefaults: try defaults())
        #expect(ignored.split(repositories).counted == repositories)
        ignored.toggle("/Users/example/site")
        let split = ignored.split(repositories)
        #expect(split.counted.map(\.name) == ["app", "tool"])
        #expect(split.ignored.map(\.name) == ["site"])
    }

    @Test func ignoredPathsPersistUntilRestored() throws {
        let userDefaults = try defaults()
        IgnoredProjectSettings(userDefaults: userDefaults).toggle("/Users/example/app")
        let reloaded = AppSettings(userDefaults: userDefaults).ignoredProjects
        #expect(reloaded.isIgnored("/Users/example/app"))
        reloaded.toggle("/Users/example/app")
        #expect(!IgnoredProjectSettings(userDefaults: userDefaults).isIgnored("/Users/example/app"))
    }
}
