import Foundation
import Testing

@testable import BethCore

@MainActor
struct UpdateSettingsTests {
    private func makeDefaults() throws -> UserDefaults {
        let name = "beth.tests.updatesettings.\(UUID().uuidString)"
        let userDefaults = try #require(UserDefaults(suiteName: name))
        userDefaults.removePersistentDomain(forName: name)
        return userDefaults
    }

    @Test func defaultsCheckAndInstallAutomatically() throws {
        let settings = UpdateSettings(userDefaults: try makeDefaults(), currentVersion: AppVersion("0.1.0"))
        #expect(settings.checksAutomatically)
        #expect(settings.installsAutomatically)
        #expect(settings.channel == .stable)
        #expect(settings.lastCheckDate == nil)
        #expect(settings.skippedVersion == nil)
    }

    @Test func aBetaBuildStartsOnTheBetaChannel() throws {
        let settings = UpdateSettings(userDefaults: try makeDefaults(), currentVersion: AppVersion("0.1.0-beta.5"))
        #expect(settings.channel == .beta)
    }

    @Test func aChosenChannelWinsOverTheDefault() throws {
        let defaults = try makeDefaults()
        let first = UpdateSettings(userDefaults: defaults, currentVersion: AppVersion("0.1.0-beta.5"))
        first.channel = .stable
        let second = UpdateSettings(userDefaults: defaults, currentVersion: AppVersion("0.1.0-beta.5"))
        #expect(second.channel == .stable)
    }

    @Test func anUpgradeWithoutAStoredInstallChoiceInstallsAutomatically() throws {
        let defaults = try makeDefaults()
        let older = UpdateSettings(userDefaults: defaults, currentVersion: nil)
        older.checksAutomatically = false
        older.channel = .beta
        let upgraded = UpdateSettings(userDefaults: defaults, currentVersion: nil)
        #expect(upgraded.installsAutomatically)
        #expect(!upgraded.checksAutomatically)
        #expect(upgraded.channel == .beta)
    }

    @Test func aStoredChoiceNotToInstallIsKept() throws {
        let defaults = try makeDefaults()
        UpdateSettings(userDefaults: defaults, currentVersion: nil).installsAutomatically = false
        #expect(!UpdateSettings(userDefaults: defaults, currentVersion: nil).installsAutomatically)
    }

    @Test func valuesPersist() throws {
        let defaults = try makeDefaults()
        let settings = UpdateSettings(userDefaults: defaults, currentVersion: nil)
        settings.checksAutomatically = false
        settings.installsAutomatically = false
        settings.skippedVersion = "v0.2.0"
        settings.notifiedVersion = "v0.2.0"
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        settings.lastCheckDate = date
        let reloaded = UpdateSettings(userDefaults: defaults, currentVersion: nil)
        #expect(!reloaded.checksAutomatically)
        #expect(!reloaded.installsAutomatically)
        #expect(reloaded.skippedVersion == "v0.2.0")
        #expect(reloaded.notifiedVersion == "v0.2.0")
        #expect(reloaded.lastCheckDate == date)
    }

    @Test func aCheckIsDueAfterADayOrWhenTheClockWentBack() throws {
        let settings = UpdateSettings(userDefaults: try makeDefaults(), currentVersion: nil)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(settings.isCheckDue(at: now))
        settings.lastCheckDate = now.addingTimeInterval(-3600)
        #expect(!settings.isCheckDue(at: now))
        settings.lastCheckDate = now.addingTimeInterval(-90_000)
        #expect(settings.isCheckDue(at: now))
        settings.lastCheckDate = now.addingTimeInterval(3600)
        #expect(settings.isCheckDue(at: now))
    }
}
