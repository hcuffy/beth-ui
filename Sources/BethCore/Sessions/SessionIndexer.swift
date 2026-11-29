import Foundation

public struct SessionIndex: Sendable, Equatable {
    public let configs: [ConfigDirectory]
    public let sessions: [IndexedSession]
}

public actor SessionIndexer {
    private struct Entry {
        var file: TranscriptFileInfo
        var cursor: TranscriptCursor
    }

    private let discovery: SessionDiscovery
    private var entries: [String: Entry] = [:]

    public init(discovery: SessionDiscovery = SessionDiscovery()) {
        self.discovery = discovery
    }

    public func refresh(now: Date = Date()) -> SessionIndex {
        let configs = discovery.configDirectories()
        var sessions: [IndexedSession] = []
        var seenPaths = Set<String>()
        for config in configs {
            for file in discovery.transcriptFiles(in: config, now: now) {
                seenPaths.insert(file.path)
                guard let entry = updatedEntry(for: file) else { continue }
                let identifier = URL(fileURLWithPath: file.path).deletingPathExtension().lastPathComponent
                sessions.append(
                    IndexedSession(id: identifier, config: config, path: file.path, modified: file.modified, summary: entry.cursor.parser.summary))
            }
        }
        entries = entries.filter { seenPaths.contains($0.key) }
        return SessionIndex(configs: configs, sessions: sessions)
    }

    private func updatedEntry(for file: TranscriptFileInfo) -> Entry? {
        let previous = entries[file.path]
        if let previous, previous.file.size == file.size, previous.file.inode == file.inode {
            let refreshed = Entry(file: file, cursor: previous.cursor)
            entries[file.path] = refreshed
            return refreshed
        }
        guard let cursor = TranscriptFileReader.advance(file, from: previous?.cursor) else { return nil }
        let entry = Entry(file: file, cursor: cursor)
        entries[file.path] = entry
        return entry
    }
}
