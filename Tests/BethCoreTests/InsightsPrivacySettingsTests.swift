import Foundation
import Testing

@testable import BethCore

@MainActor
struct InsightsPrivacySettingsTests {
    private func makeDefaults() throws -> UserDefaults {
        let name = "beth.tests.insightsprivacy.\(UUID().uuidString)"
        let userDefaults = try #require(UserDefaults(suiteName: name))
        userDefaults.removePersistentDomain(forName: name)
        return userDefaults
    }

    @Test func privacyDefaultsAreOnWithEmptyLists() throws {
        let settings = InsightsSettings(userDefaults: try makeDefaults())
        #expect(settings.redactsPersonalData)
        #expect(settings.redactsNames)
        #expect(settings.denyTerms.isEmpty)
        #expect(settings.allowTerms.isEmpty)
        #expect(settings.privacyConfiguration == PrivacyGuardConfiguration.standard)
    }

    @Test func privacyValuesPersistUnderTheirKeys() throws {
        let defaults = try makeDefaults()
        let settings = InsightsSettings(userDefaults: defaults)
        settings.redactsPersonalData = false
        settings.redactsNames = false
        settings.addDenyTerm("Orion")
        settings.addAllowTerm("Paris")
        #expect(defaults.object(forKey: "insightsPIIRedactionEnabled") as? Bool == false)
        #expect(defaults.object(forKey: "insightsNameRedactionEnabled") as? Bool == false)
        #expect(defaults.stringArray(forKey: "insightsPrivacyDenyTerms") == ["Orion"])
        #expect(defaults.stringArray(forKey: "insightsPrivacyAllowTerms") == ["Paris"])
        let reloaded = InsightsSettings(userDefaults: defaults)
        #expect(
            reloaded.privacyConfiguration
                == PrivacyGuardConfiguration(redactsPersonalData: false, redactsNames: false, denyTerms: ["Orion"], allowTerms: ["Paris"]))
    }

    @Test func termsAreTrimmedAndRejectDuplicatesIgnoringCase() throws {
        let settings = InsightsSettings(userDefaults: try makeDefaults())
        #expect(settings.addDenyTerm("  Orion  "))
        #expect(!settings.addDenyTerm("orion"))
        #expect(!settings.addDenyTerm("   "))
        #expect(!settings.addDenyTerm(String(repeating: "x", count: InsightsSettings.maximumTermLength + 1)))
        #expect(settings.denyTerms == ["Orion"])
        settings.removeDenyTerm("Orion")
        #expect(settings.denyTerms.isEmpty)
        #expect(settings.addAllowTerm("Paris"))
        #expect(!settings.addAllowTerm("PARIS"))
        settings.removeAllowTerm("Paris")
        #expect(settings.allowTerms.isEmpty)
    }

    @Test func termListsHaveAnUpperLimit() throws {
        let settings = InsightsSettings(userDefaults: try makeDefaults())
        for index in 0..<InsightsSettings.maximumTermCount {
            #expect(settings.addAllowTerm("term\(index)"))
        }
        #expect(!settings.addAllowTerm("one more"))
        #expect(settings.allowTerms.count == InsightsSettings.maximumTermCount)
    }

    @Test func settingKeysAreNotSecretLike() {
        for key in ["insightsPIIRedactionEnabled", "insightsNameRedactionEnabled", "insightsPrivacyDenyTerms", "insightsPrivacyAllowTerms"] {
            #expect(!SecretDetector.isSecretLikeName(key))
        }
    }

    @Test func guardHolderKeepsTheAppliedConfiguration() {
        let original = InsightPrivacyGuard.current
        defer { InsightPrivacyGuard.apply(original) }
        InsightPrivacyGuard.apply(original)
        #expect(InsightPrivacyGuard.current == original)
    }
}
