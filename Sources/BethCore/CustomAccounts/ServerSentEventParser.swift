import Foundation

public struct ServerSentEvent: Equatable, Sendable {
    public var name: String?
    public var data: String
}

public struct ServerSentEventParser: Sendable {
    private var name: String?
    private var dataLines: [String] = []
    public private(set) var dataByteCount = 0

    public init() {}

    public mutating func feed(line: String) -> ServerSentEvent? {
        if line.isEmpty {
            return dispatch()
        }
        guard !line.hasPrefix(":") else { return nil }
        let field: Substring
        var value: Substring
        if let separator = line.firstIndex(of: ":") {
            field = line[..<separator]
            value = line[line.index(after: separator)...]
            if value.first == " " { value = value.dropFirst() }
        } else {
            field = Substring(line)
            value = ""
        }
        switch field {
        case "data":
            dataLines.append(String(value))
            dataByteCount += value.utf8.count + 1
        case "event": name = String(value)
        default: break
        }
        return nil
    }

    public mutating func finish() -> ServerSentEvent? {
        dispatch()
    }

    private mutating func dispatch() -> ServerSentEvent? {
        defer {
            name = nil
            dataLines = []
            dataByteCount = 0
        }
        guard !dataLines.isEmpty else { return nil }
        return ServerSentEvent(name: name, data: dataLines.joined(separator: "\n"))
    }

    public static func firstData(matching id: Int, in text: String) -> Data? {
        var parser = ServerSentEventParser()
        var lines = text.components(separatedBy: "\n").map { $0.hasSuffix("\r") ? String($0.dropLast()) : $0 }
        lines.append("")
        for line in lines {
            if let event = parser.feed(line: line), let data = event.data.data(using: .utf8), JsonRpc.responseId(of: data) == id {
                return data
            }
        }
        return nil
    }
}

public struct McpLineBuffer: Sendable {
    public static let defaultLimit = 1_048_576

    private var pending = Data()
    private let limit: Int

    public init(limit: Int = McpLineBuffer.defaultLimit) {
        self.limit = limit
    }

    public mutating func append(_ data: Data) throws(McpTestError) -> [Data] {
        guard data.contains(0x0A) else {
            pending.append(data)
            guard pending.count <= limit else { throw .responseTooLarge }
            return []
        }
        pending.append(data)
        var lines: [Data] = []
        var lineStart = pending.startIndex
        var searchStart = pending.endIndex - data.count
        while let newline = pending[searchStart...].firstIndex(of: 0x0A) {
            var line = pending[lineStart..<newline]
            if line.last == 0x0D { line = line.dropLast() }
            guard line.count <= limit else { throw .responseTooLarge }
            lines.append(Data(line))
            lineStart = pending.index(after: newline)
            searchStart = lineStart
        }
        pending = Data(pending[lineStart...])
        guard pending.count <= limit else { throw .responseTooLarge }
        return lines
    }

    public mutating func flush() -> Data? {
        defer { pending = Data() }
        return pending.isEmpty ? nil : pending
    }
}
