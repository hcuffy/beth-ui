import Foundation
import Synchronization

@testable import BethCore

final class ScriptedTaskClient: TaskClient, Sendable {
    let source: TaskSource
    private let result: Mutex<TaskFetchResult>

    init(source: TaskSource, result: TaskFetchResult) {
        self.source = source
        self.result = Mutex(result)
    }

    func set(_ newResult: TaskFetchResult) {
        result.withLock { $0 = newResult }
    }

    func currentAccount() async throws(TaskClientError) -> TaskAccount {
        TaskAccount(login: "test-user", displayName: "Test User")
    }

    func assignedItems() async throws(TaskClientError) -> [WorkItem] {
        result.withLock { $0 }.items
    }

    func fetchAssigned() async throws(TaskClientError) -> TaskFetchResult {
        result.withLock { $0 }
    }
}

final class TestClock: Sendable {
    private let seconds = Mutex(1000.0)

    var now: Date { Date(timeIntervalSince1970: seconds.withLock { $0 }) }

    func advance(by interval: Double = 100) {
        seconds.withLock { $0 += interval }
    }
}
