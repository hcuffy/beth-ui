import Foundation

public actor SessionContentIndex: SessionContentSearching {
    public static let defaultMemoryLimit = 64 * 1024 * 1024
    public static let defaultMaximumHits = 200

    private struct Entry {
        var inode: UInt64
        var size: UInt64
        var offset: UInt64
        var messages: [IndexedMessage]
        var byteCost = 0
        var lastUsed = 0
    }

    private var entries: [String: Entry] = [:]
    private var useCounter = 0
    private let memoryLimit: Int
    private let maximumHits: Int

    public init(memoryLimit: Int = SessionContentIndex.defaultMemoryLimit, maximumHits: Int = SessionContentIndex.defaultMaximumHits) {
        self.memoryLimit = memoryLimit
        self.maximumHits = maximumHits
    }

    public var indexedFileCount: Int { entries.count }
    var indexedByteCount: Int { entries.values.reduce(0) { $0 + $1.byteCost } }
    private(set) var scanCount = 0

    public func clear() {
        entries = [:]
    }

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
            if hits.count >= maximumHits { break }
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
        if let existing = entry, existing.size == state.size {
            touch(path)
            return existing.messages
        }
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
        current.byteCost = Self.byteCost(of: current.messages)
        store(current, at: path)
        return current.messages
    }

    private func touch(_ path: String) {
        useCounter += 1
        entries[path]?.lastUsed = useCounter
    }

    private func store(_ entry: Entry, at path: String) {
        guard entry.byteCost <= memoryLimit else {
            entries[path] = nil
            return
        }
        useCounter += 1
        var stored = entry
        stored.lastUsed = useCounter
        entries[path] = stored
        var total = indexedByteCount
        for (key, _) in entries.sorted(by: { $0.value.lastUsed < $1.value.lastUsed }) where total > memoryLimit && key != path {
            total -= entries[key]?.byteCost ?? 0
            entries[key] = nil
        }
    }

    private static func byteCost(of messages: [IndexedMessage]) -> Int {
        messages.reduce(0) { $0 + $1.text.utf8.count + $1.folded.utf8.count }
    }

    private static func fileState(path: String) -> (inode: UInt64, size: UInt64)? {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: path) else { return nil }
        let inode = (attributes[.systemFileNumber] as? NSNumber)?.uint64Value ?? 0
        let size = (attributes[.size] as? NSNumber)?.uint64Value ?? 0
        return (inode, size)
    }
}
