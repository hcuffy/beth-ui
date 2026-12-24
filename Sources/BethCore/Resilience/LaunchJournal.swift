import Foundation

public enum LaunchPhase: Codable, Equatable, Sendable {
    case starting(FeatureId?)
    case stable
    case exitedCleanly
}

public struct LaunchRecord: Codable, Equatable, Sendable {
    public let startedAt: Date
    public let appVersion: String
    public internal(set) var phase: LaunchPhase
}

public enum LaunchJournalError: Error, Equatable {
    case unreadableFile
    case writeFailed(String)
}

struct LaunchJournalDocument: Codable {
    static let currentVersion = 1

    var version: Int
    var launches: [LaunchRecord]
}

public struct LaunchJournal: Sendable {
    static let recordLimit = 8

    private let url: URL
    private let now: @Sendable () -> Date

    public init(url: URL = LaunchJournal.defaultURL, now: @escaping @Sendable () -> Date = { Date() }) {
        self.url = url
        self.now = now
    }

    public static var defaultURL: URL {
        URL(fileURLWithPath: BethSupportPaths.defaultDirectory).appendingPathComponent("launch-journal.json")
    }

    public func load() throws -> [LaunchRecord] {
        guard FileManager.default.fileExists(atPath: url.path) else { return [] }
        guard let data = FileManager.default.contents(atPath: url.path),
            let document = try? JSONDecoder().decode(LaunchJournalDocument.self, from: data),
            document.version <= LaunchJournalDocument.currentVersion
        else { throw LaunchJournalError.unreadableFile }
        return document.launches
    }

    public func beginLaunch(appVersion: String) throws {
        let record = LaunchRecord(startedAt: now(), appVersion: appVersion, phase: .starting(nil))
        try save(((try? load()) ?? []) + [record])
    }

    public func migrateRunMarker(path: String, appVersion: String) throws {
        let manager = FileManager.default
        guard manager.fileExists(atPath: path) else { return }
        let startedAt = (try? manager.attributesOfItem(atPath: path))?[.modificationDate] as? Date
        let record = LaunchRecord(startedAt: startedAt ?? now(), appVersion: appVersion, phase: .starting(nil))
        try save(((try? load()) ?? []) + [record])
        try manager.removeItem(atPath: path)
    }

    public func enter(_ feature: FeatureId) throws {
        try updateCurrent { phase in
            if case .starting = phase { phase = .starting(feature) }
        }
    }

    public func leave() throws {
        try updateCurrent { phase in
            if case .starting = phase { phase = .starting(nil) }
        }
    }

    public func markStable() throws {
        try updateCurrent { phase in
            if case .starting = phase { phase = .stable }
        }
    }

    public func markCleanExit() throws {
        try updateCurrent { $0 = .exitedCleanly }
    }

    private func updateCurrent(_ change: (inout LaunchPhase) -> Void) throws {
        var records = try load()
        guard let index = records.indices.last else { return }
        let previous = records[index].phase
        change(&records[index].phase)
        guard records[index].phase != previous else { return }
        try save(records)
    }

    private func save(_ records: [LaunchRecord]) throws {
        let manager = FileManager.default
        let directory = url.deletingLastPathComponent().path
        let temporaryPath = url.path + ".tmp"
        let document = LaunchJournalDocument(version: LaunchJournalDocument.currentVersion, launches: Array(records.suffix(Self.recordLimit)))
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(document)
            if !manager.fileExists(atPath: directory) {
                try manager.createDirectory(atPath: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            }
            try? manager.removeItem(atPath: temporaryPath)
            guard manager.createFile(atPath: temporaryPath, contents: data, attributes: [.posixPermissions: 0o600]) else {
                throw LaunchJournalError.writeFailed("Could not create the temporary file.")
            }
            guard rename(temporaryPath, url.path) == 0 else {
                throw LaunchJournalError.writeFailed(String(cString: strerror(errno)))
            }
        } catch let error as LaunchJournalError {
            try? manager.removeItem(atPath: temporaryPath)
            throw error
        } catch {
            try? manager.removeItem(atPath: temporaryPath)
            throw LaunchJournalError.writeFailed("\(error)")
        }
    }
}
