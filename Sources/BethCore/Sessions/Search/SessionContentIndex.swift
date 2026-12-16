import Foundation

public actor SessionContentIndex: SessionContentSearching {
    private struct Entry {
        var inode: UInt64
        var size: UInt64
        var offset: UInt64
        var messages: [IndexedMessage]
    }

    private var entries: [String: Entry] = [:]

    public init() {}

    public var indexedFileCount: Int { entries.count }
    private(set) var scanCount = 0

    public func search(query: String, in snapshots: [SessionSnapshot]) async -> SessionSearchResults {
        let words = SearchText.words(in: query)
        guard !words.isEmpty else { return SessionSearchResults(query: query, words: [], hits: []) }
        let paths = Set(snapshots.map(\.session.path))
        entries = entries.filter { paths.contains($0.key) }
        var hits: [SessionSearchHit] = []
        for snapshot in snapshots {
            guard !Task.isCancelled else { return SessionSearchResults(query: query, words: words, hits: []) }
            let messages = refreshedMessages(path: snapshot.session.path)
            if let hit = SessionSearchMatcher.hit(for: snapshot, messages: messages, words: words) { hits.append(hit) }
        }
        return SessionSearchResults(query: query, words: words, hits: hits)
    }

    private func refreshedMessages(path: String) -> [IndexedMessage] {
        guard let state = Self.fileState(path: path) else {
            entries[path] = nil
            return []
        }
        var entry = entries[path]
        if let existing = entry, existing.inode != state.inode || state.size < existing.offset { entry = nil }
        if let existing = entry, existing.size == state.size { return existing.messages }
        scanCount += 1
        var current = entry ?? Entry(inode: state.inode, size: state.size, offset: 0, messages: [])
        var added: [IndexedMessage] = []
        guard
            let consumed = TranscriptLineScanner.scan(
                path: path, from: current.offset,
                onLine: { line in
                    guard let message = TranscriptMessageReader.message(from: line) else { return }
                    added.append(IndexedMessage(role: message.role, text: message.text, folded: SearchText.fold(message.text)))
                })
        else {
            entries[path] = nil
            return []
        }
        current.messages.append(contentsOf: added)
        current.offset = consumed
        current.size = state.size
        entries[path] = current
        return current.messages
    }

    private static func fileState(path: String) -> (inode: UInt64, size: UInt64)? {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: path) else { return nil }
        let inode = (attributes[.systemFileNumber] as? NSNumber)?.uint64Value ?? 0
        let size = (attributes[.size] as? NSNumber)?.uint64Value ?? 0
        return (inode, size)
    }
}
