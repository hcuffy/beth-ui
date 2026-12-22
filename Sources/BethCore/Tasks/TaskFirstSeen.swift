import Foundation

public struct TaskFirstSeenStorage: Sendable {
    private let directory: String
    private let filePath: String

    public init(paths: BethSupportPaths = BethSupportPaths()) {
        directory = paths.directory
        filePath = paths.taskFirstSeen
    }

    public func load() -> [String: Date] {
        guard let data = FileManager.default.contents(atPath: filePath) else { return [:] }
        return (try? JSONDecoder().decode([String: Date].self, from: data)) ?? [:]
    }

    public func save(_ dates: [String: Date]) throws {
        let manager = FileManager.default
        if !manager.fileExists(atPath: directory) {
            try manager.createDirectory(atPath: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        }
        try JSONEncoder().encode(dates).write(to: URL(fileURLWithPath: filePath), options: .atomic)
        try manager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: filePath)
    }
}

struct TaskFirstSeenLedger {
    private let storage: TaskFirstSeenStorage?
    private var dates: [String: Date] = [:]
    private var isLoaded = false

    init(storage: TaskFirstSeenStorage?) {
        self.storage = storage
    }

    private mutating func load() {
        guard !isLoaded else { return }
        isLoaded = true
        dates = storage?.load() ?? [:]
    }

    mutating func stamp(_ items: [WorkItem], from source: TaskSource, at now: Date) -> [WorkItem] {
        load()
        let stamped = items.map { item in
            var item = item
            item.assignedAt = dates[item.id] ?? now
            return item
        }
        var updated = dates.filter { !$0.key.hasPrefix(source.rawValue + ":") }
        for item in stamped { updated[item.id] = item.assignedAt }
        if updated != dates {
            dates = updated
            try? storage?.save(dates)
        }
        return stamped
    }
}
