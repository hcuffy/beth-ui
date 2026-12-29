public struct InboxStorageNotices: Equatable, Sendable {
    public var lines: [String]

    public init(_ problems: [String?]) {
        lines = problems.compactMap(\.self)
    }
}

extension McpWidgetsStore {
    public func inboxNotices(beside problems: [String?]) -> InboxStorageNotices {
        InboxStorageNotices(problems + [storageProblem])
    }
}
