import Foundation
import Testing

@testable import BethCore

@MainActor
struct InsightsSettingsTests {
    private func makeDefaults() throws -> UserDefaults {
        let name = "beth.tests.insightsettings.\(UUID().uuidString)"
        let userDefaults = try #require(UserDefaults(suiteName: name))
        userDefaults.removePersistentDomain(forName: name)
        return userDefaults
    }

    @Test func defaultsAreOffManualAndNoFolders() throws {
        let settings = InsightsSettings(userDefaults: try makeDefaults())
        #expect(!settings.isEnabled)
        #expect(settings.scansSkills && settings.scansSessions && settings.scansGit && settings.scansApps)
        #expect(settings.schedule == .manualOnly)
        #expect(settings.roots.isEmpty)
        #expect(settings.lastScanDate == nil)
        #expect(!settings.isDue(now: Date()))
    }

    @Test func valuesPersist() throws {
        let defaults = try makeDefaults()
        let settings = InsightsSettings(userDefaults: defaults)
        settings.isEnabled = true
        settings.scansGit = false
        settings.schedule = .weekly
        settings.addRoot("/Users/example/projects")
        settings.lastScanDate = Date(timeIntervalSince1970: 5)
        let reloaded = InsightsSettings(userDefaults: defaults)
        #expect(reloaded.isEnabled && !reloaded.scansGit)
        #expect(reloaded.schedule == .weekly)
        #expect(reloaded.roots == ["/Users/example/projects"])
        #expect(reloaded.lastScanDate == Date(timeIntervalSince1970: 5))
    }

    @Test func rootsRejectDuplicatesProtectedAndRootFolders() throws {
        let settings = InsightsSettings(userDefaults: try makeDefaults())
        #expect(settings.addRoot("/Users/example/projects"))
        #expect(!settings.addRoot("/Users/example/projects/"))
        #expect(!settings.addRoot("/Users/example/.ssh"))
        #expect(!settings.addRoot("/"))
        settings.removeRoot("/Users/example/projects")
        #expect(settings.roots.isEmpty)
    }

    @Test func scheduleDecidesWhenAScanIsDue() throws {
        let settings = InsightsSettings(userDefaults: try makeDefaults())
        let now = Date(timeIntervalSince1970: 10_000_000)
        settings.isEnabled = true
        settings.schedule = .daily
        #expect(settings.isDue(now: now))
        settings.lastScanDate = now - 23 * 3600
        #expect(!settings.isDue(now: now))
        settings.lastScanDate = now - 24 * 3600
        #expect(settings.isDue(now: now))
        settings.schedule = .weekly
        #expect(!settings.isDue(now: now))
        settings.isEnabled = false
        settings.lastScanDate = nil
        #expect(!settings.isDue(now: now))
    }

    @Test func scanRequestCarriesSourcesAndRoots() throws {
        let settings = InsightsSettings(userDefaults: try makeDefaults())
        settings.scansApps = false
        settings.addRoot("/Users/example/projects")
        #expect(settings.scanRequest.sources == InsightSourceSelection(skills: true, sessions: true, git: true, apps: false))
        #expect(settings.scanRequest.roots == ["/Users/example/projects"])
    }
}
