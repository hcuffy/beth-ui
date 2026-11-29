import Foundation

public enum LineEnding: Sendable, Equatable {
    case lineFeed
    case carriageReturnLineFeed

    public var text: String {
        self == .lineFeed ? "\n" : "\r\n"
    }
}

public struct TextLines: Sendable, Equatable {
    public let lines: [String]
    public let lineEnding: LineEnding
    public let hasTrailingNewline: Bool

    public init(_ text: String) {
        let bytes = Array(text.utf8)
        var slices = bytes.split(separator: 0x0A, omittingEmptySubsequences: false)
        let newlineCount = slices.count - 1
        var windowsCount = 0
        for index in bytes.indices where bytes[index] == 0x0A && index > 0 && bytes[index - 1] == 0x0D {
            windowsCount += 1
        }
        let ending: LineEnding = windowsCount > 0 && windowsCount * 2 > newlineCount ? .carriageReturnLineFeed : .lineFeed
        let endsWithNewline = bytes.last == 0x0A
        if endsWithNewline {
            slices.removeLast()
        }
        if bytes.isEmpty {
            slices = []
        }
        lines = slices.map { slice in
            var content = slice
            if ending == .carriageReturnLineFeed, content.last == 0x0D {
                content = content.dropLast()
            }
            return String(decoding: content, as: UTF8.self)
        }
        lineEnding = ending
        hasTrailingNewline = endsWithNewline
    }

    public static func render(lines: [String], lineEnding: LineEnding, hasTrailingNewline: Bool) -> String {
        guard !lines.isEmpty else { return hasTrailingNewline ? lineEnding.text : "" }
        let joined = lines.joined(separator: lineEnding.text)
        return hasTrailingNewline ? joined + lineEnding.text : joined
    }

    public static func lines(fromEditedText text: String) -> [String] {
        guard !text.isEmpty else { return [] }
        var normalized = text.replacingOccurrences(of: "\r\n", with: "\n")
        if normalized.hasSuffix("\n") {
            normalized.removeLast()
        }
        return normalized.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    }

    public static func lines(fromEditor text: String) -> [String] {
        guard !text.isEmpty else { return [] }
        return text.replacingOccurrences(of: "\r\n", with: "\n").split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    }
}
