import Foundation

public actor HookEventReader {
    public static let rotationThreshold: UInt64 = 1_000_000

    private let paths: BethSupportPaths
    private var offset: UInt64 = 0
    private var inode: UInt64 = 0

    public init(paths: BethSupportPaths) {
        self.paths = paths
    }

    public func readNewEvents() -> [HookEvent] {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: paths.events) else {
            offset = 0
            return []
        }
        let size = (attributes[.size] as? NSNumber)?.uint64Value ?? 0
        let currentInode = (attributes[.systemFileNumber] as? NSNumber)?.uint64Value ?? 0
        if currentInode != inode || size < offset {
            offset = 0
            inode = currentInode
        }
        let events = readLines(from: offset)
        if offset >= Self.rotationThreshold {
            rotate()
        }
        return events
    }

    private func readLines(from start: UInt64) -> [HookEvent] {
        guard let handle = FileHandle(forReadingAtPath: paths.events) else { return [] }
        defer { try? handle.close() }
        guard (try? handle.seek(toOffset: start)) != nil, let data = try? handle.readToEnd(), !data.isEmpty else { return [] }
        guard let lastNewline = data.lastIndex(of: 0x0A) else { return [] }
        let complete = data[data.startIndex...lastNewline]
        offset = start + UInt64(complete.count)
        let text = String(decoding: complete, as: UTF8.self)
        return text.split(separator: "\n").compactMap { HookEventParser.parse(line: String($0)) }
    }

    private func rotate() {
        let manager = FileManager.default
        try? manager.removeItem(atPath: paths.rotatedEvents)
        guard (try? manager.moveItem(atPath: paths.events, toPath: paths.rotatedEvents)) != nil else { return }
        offset = 0
        inode = 0
    }
}
