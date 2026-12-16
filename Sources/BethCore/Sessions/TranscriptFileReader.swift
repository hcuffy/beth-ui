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
        return cursor
    }
}
