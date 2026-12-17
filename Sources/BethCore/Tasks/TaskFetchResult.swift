import Foundation

public struct TaskFetchResult: Equatable, Sendable {
    public var items: [WorkItem]
    public var isTruncated: Bool
    public var partialFailure: TaskClientError?
    public var notificationsFailed = false

    public init(items: [WorkItem], isTruncated: Bool = false, partialFailure: TaskClientError? = nil) {
        self.items = items
        self.isTruncated = isTruncated
        self.partialFailure = partialFailure
    }
}

extension TaskClient {
    public func fetchAssigned() async throws(TaskClientError) -> TaskFetchResult {
        TaskFetchResult(items: try await assignedItems())
    }
}

struct PagedItems<Element> {
    var items: [Element] = []
    var isTruncated = false
    var failure: TaskClientError?
}

struct PageOutcome<Element, Cursor> {
    var items: [Element]
    var next: Cursor?
}

enum TaskPaging {
    static let maxPages = 10

    static func collect<Element, Cursor>(
        from start: Cursor,
        fetch: (Cursor) async throws(TaskClientError) -> PageOutcome<Element, Cursor>
    ) async throws(TaskClientError) -> PagedItems<Element> {
        var paged = PagedItems<Element>()
        var cursor: Cursor? = start
        var pages = 0
        while let current = cursor {
            guard pages < maxPages else {
                paged.isTruncated = true
                return paged
            }
            do {
                let outcome = try await fetch(current)
                paged.items += outcome.items
                cursor = outcome.next
                pages += 1
            } catch {
                guard pages > 0 else { throw error }
                paged.failure = error
                return paged
            }
        }
        return paged
    }
}
