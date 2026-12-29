import Foundation

public struct TranscriptCursor: Sendable, Equatable {
    public var inode: UInt64
    public var offset: UInt64
    public var parser: TranscriptParser
}

public struct TranscriptFileInfo: Sendable, Equatable {
    public let path: String
    public let inode: UInt64
    public let size: UInt64
    public let modified: Date
}

public enum TranscriptFileReader {
    public static func advance(_ file: TranscriptFileInfo, from previous: TranscriptCursor?) -> TranscriptCursor? {
        var cursor = TranscriptCursor(inode: file.inode, offset: 0, parser: TranscriptParser())
        if let previous, previous.inode == file.inode, file.size >= previous.offset {
            cursor = previous
        }
        guard let consumed = TranscriptLineScanner.scan(path: file.path, from: cursor.offset, onLine: { cursor.parser.consume(line: $0) }) else {
            return nil
        }
        cursor.offset = consumed
        if consumed == 0, file.size > 0, !startsAsRecord(path: file.path) { cursor.parser.markDamaged() }
        return cursor
    }

    private static func startsAsRecord(path: String) -> Bool {
        guard let handle = FileHandle(forReadingAtPath: path) else { return false }
        defer { try? handle.close() }
        return (try? handle.read(upToCount: 1)) == Data("{".utf8)
    }
}
