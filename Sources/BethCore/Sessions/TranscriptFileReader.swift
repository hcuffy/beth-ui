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
    static let chunkSize = 1 << 20

    public static func advance(_ file: TranscriptFileInfo, from previous: TranscriptCursor?) -> TranscriptCursor? {
        var cursor = TranscriptCursor(inode: file.inode, offset: 0, parser: TranscriptParser())
        if let previous, previous.inode == file.inode, file.size >= previous.offset {
            cursor = previous
        }
        guard let handle = FileHandle(forReadingAtPath: file.path) else { return nil }
        defer { try? handle.close() }
        do {
            try handle.seek(toOffset: cursor.offset)
        } catch {
            return nil
        }
        var carry = Data()
        var consumed = cursor.offset
        while let chunk = try? handle.read(upToCount: chunkSize), !chunk.isEmpty {
            carry.append(chunk)
            var start = carry.startIndex
            while let newline = carry[start...].firstIndex(of: 0x0A) {
                cursor.parser.consume(line: Data(carry[start..<newline]))
                consumed += UInt64(newline - start + 1)
                start = newline + 1
            }
            carry = Data(carry[start...])
        }
        cursor.offset = consumed
        return cursor
    }
}
