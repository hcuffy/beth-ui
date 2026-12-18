import Foundation

public enum TranscriptLineScanner {
    static let chunkSize = 1 << 20

    public static func scan(path: String, from offset: UInt64, onLine: (Data) -> Void) -> UInt64? {
        guard let handle = FileHandle(forReadingAtPath: path) else { return nil }
        defer { try? handle.close() }
        do {
            try handle.seek(toOffset: offset)
        } catch {
            return nil
        }
        var carry = Data()
        var consumed = offset
        while let chunk = try? handle.read(upToCount: chunkSize), !chunk.isEmpty {
            carry.append(chunk)
            var start = carry.startIndex
            while let newline = carry[start...].firstIndex(of: 0x0A) {
                onLine(Data(carry[start..<newline]))
                consumed += UInt64(newline - start + 1)
                start = newline + 1
            }
            carry = Data(carry[start...])
        }
        return consumed
    }
}
