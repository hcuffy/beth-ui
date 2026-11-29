import Foundation
import Testing

@testable import BethCore

struct TaskNoteMergerTests {
    private let base = Date(timeIntervalSince1970: 1_800_000_000)

    private func item(_ identifier: String, kind: WorkItemKind = .issue) -> WorkItem {
        var value = WorkItem(
            source: .github, kind: kind, identifier: identifier, title: "Title",
            url: URL(string: "https://example.com/example/app/1") ?? URL(fileURLWithPath: "/"))
        value.projectPath = "example/app"
        return value
    }

    private func note(_ id: String, identifier: String, reason: WorkItemAttentionReason?, offset: TimeInterval = 0) -> TaskNote {
        TaskNote(
            id: id, projectPath: "example/app", identifier: identifier, reason: reason, date: base.addingTimeInterval(offset),
            actorName: "actor \(id)", standalone: nil)
    }

    private func standaloneNote(_ id: String, reason: WorkItemAttentionReason?) -> TaskNote {
        var value = note(id, identifier: "#9", reason: reason)
        value.standalone = item("#9", kind: .notification)
        return value
    }

    @Test func commentNoteAttachesToMatchingItem() throws {
        let items = TaskNoteMerger.merge([note("n1", identifier: "#5", reason: .newComment)], into: [item("#5")])
        #expect(items.count == 1)
        let attention = try #require(items.first?.attention)
        #expect(attention.reasons == [.newComment])
        #expect(attention.notificationIds == ["n1"])
        #expect(attention.commentNotificationIds == ["n1"])
    }

    @Test func twoNotesForOneItemShareOneAttention() throws {
        let notes = [note("a", identifier: "#3", reason: .newComment), note("b", identifier: "#3", reason: .newlyAssigned, offset: 60)]
        let items = TaskNoteMerger.merge(notes, into: [item("#3")])
        #expect(items.count == 1)
        let attention = try #require(items.first?.attention)
        #expect(attention.notificationIds == ["a", "b"])
        #expect(attention.commentNotificationIds == ["a"])
        #expect(attention.reasons == [.newComment, .newlyAssigned])
        #expect(attention.actorName == "actor b")
        #expect(attention.latestDate == base.addingTimeInterval(60))
    }

    @Test func reasonlessMatchedNoteIsDropped() {
        var value = note("n1", identifier: "#3", reason: nil)
        value.standalone = item("#3", kind: .notification)
        let items = TaskNoteMerger.merge([value], into: [item("#3")])
        #expect(items.count == 1)
        #expect(items.first?.attention == nil)
    }

    @Test func unmatchedNoteBecomesStandalone() throws {
        let items = TaskNoteMerger.merge([standaloneNote("n1", reason: .newComment)], into: [])
        #expect(items.count == 1)
        let standalone = try #require(items.first)
        #expect(standalone.kind == .notification)
        #expect(standalone.attention?.notificationIds == ["n1"])
        #expect(standalone.attention?.reasons == [.newComment])
    }

    @Test func unmatchedNoteWithoutStandaloneIsDropped() {
        #expect(TaskNoteMerger.merge([note("n1", identifier: "#9", reason: .newComment)], into: []).isEmpty)
    }

    @Test func sameStandaloneTwiceIsOneItem() throws {
        let items = TaskNoteMerger.merge([standaloneNote("a", reason: nil), standaloneNote("b", reason: .newComment)], into: [])
        #expect(items.count == 1)
        let attention = try #require(items.first?.attention)
        #expect(attention.notificationIds == ["a", "b"])
        #expect(attention.reasons == [.newComment])
    }

    @Test func notificationItemsNeverMatch() {
        let items = TaskNoteMerger.merge([note("n1", identifier: "#9", reason: .newComment)], into: [item("#9", kind: .notification)])
        #expect(items.count == 1)
        #expect(items.first?.attention == nil)
    }
}
