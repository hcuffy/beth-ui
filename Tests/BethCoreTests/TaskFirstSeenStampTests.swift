import Foundation
import Testing

@testable import BethCore

struct TaskFirstSeenStampTests {
    @Test func keepsTheFirstDateAndForgetsUnassignedTasks() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let storage = TaskFirstSeenStorage(paths: BethSupportPaths(directory: directory.path))
        let item = try LabelSamples.item("ENG-1")
        let early = Date(timeIntervalSince1970: 100)
        let late = Date(timeIntervalSince1970: 200)

        var ledger = TaskFirstSeenLedger(storage: storage)
        #expect(ledger.stamp([item], from: .linear, at: early).first?.assignedAt == early)
        var reloaded = TaskFirstSeenLedger(storage: storage)
        #expect(reloaded.stamp([item], from: .linear, at: late).first?.assignedAt == early)
        _ = reloaded.stamp([], from: .linear, at: late)
        #expect(reloaded.stamp([item], from: .linear, at: late).first?.assignedAt == late)
    }
}
