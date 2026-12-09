import Foundation
import Testing

@testable import BethCore

@MainActor
struct SectionAlertLevelTests {
    private func settings() throws -> (SectionAlertSettings, UserDefaults) {
        let defaults = try #require(UserDefaults(suiteName: "SectionAlertLevelTests." + UUID().uuidString))
        return (SectionAlertSettings(userDefaults: defaults), defaults)
    }

    @Test func silentKeepsCountsAndDeadSilentRemovesThem() throws {
        let (alerts, defaults) = try settings()
        alerts.setLevel(.silent, for: .tasks)
        #expect(!alerts.allowsNotifications(from: .tasks))
        #expect(alerts.isShown(.tasks))
        alerts.setLevel(.hidden, for: .slack)
        #expect(!alerts.isShown(AlertArea(block: .slack)))
        #expect(alerts.isShown(AlertArea(block: .timer)))
        #expect(SectionAlertSettings(userDefaults: defaults).level(for: .slack) == .hidden)
    }

    @Test func hiddenSectionsLeaveTheInboxCount() throws {
        let (alerts, _) = try settings()
        let task = InboxEntry(
            id: "one", reason: .newAssignment, date: .distantPast, revision: "1", content: .workItem(try LabelSamples.item("ENG-1")))
        #expect(alerts.counted([task]).count == 1)
        alerts.setLevel(.hidden, for: .tasks)
        #expect(alerts.counted([task]).isEmpty)
    }
}
