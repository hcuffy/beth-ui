import Foundation

public struct ConnectorHttpRequest: Equatable, Sendable {
    public var method: String
    public var path: String
    public var headers: [String: String]
    public var body: Data

    public init(method: String, path: String, headers: [String: String] = [:], body: Data = Data()) {
        self.method = method
        self.path = path
        self.headers = headers
        self.body = body
    }

    public func header(_ name: String) -> String? {
        headers[name.lowercased()]
    }
}

public enum ConnectorHttpParseResult: Equatable, Sendable {
    case incomplete
    case complete(ConnectorHttpRequest)
    case rejected(status: Int)
}

public enum ConnectorHttpParser {
    private static let terminator = Data("\r\n\r\n".utf8)
    private static let tokenCharacters = Set("!#$%&'*+-.^_`|~0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ")

    public static func parse(_ data: Data) -> ConnectorHttpParseResult {
        switch parseHead(data) {
        case .incomplete: return .incomplete
        case .rejected(let status): return .rejected(status: status)
        case .parsed(let request, let bodyStart): return body(of: data, after: bodyStart, request: request)
        }
    }

    public static func head(_ data: Data) -> ConnectorHttpRequest? {
        guard case .parsed(let request, _) = parseHead(data) else { return nil }
        return request
    }

    private enum HeadResult {
        case incomplete
        case rejected(Int)
        case parsed(ConnectorHttpRequest, bodyStart: Int)
    }

    private static func parseHead(_ data: Data) -> HeadResult {
        guard let boundary = data.range(of: terminator) else {
            return data.count > ConnectorLimits.maximumHeaderBytes ? .rejected(431) : .incomplete
        }
        guard boundary.lowerBound - data.startIndex <= ConnectorLimits.maximumHeaderBytes else { return .rejected(431) }
        guard let head = String(data: data[data.startIndex..<boundary.lowerBound], encoding: .utf8), !hasControlCharacter(head) else {
            return .rejected(400)
        }
        let lines = head.components(separatedBy: "\r\n")
        let target: (method: String, path: String)
        switch requestLine(lines[0]) {
        case .success(let parsed): target = parsed
        case .failure(let failure): return .rejected(failure.status)
        }
        switch headerFields(Array(lines.dropFirst())) {
        case .success(let headers):
            return .parsed(ConnectorHttpRequest(method: target.method, path: target.path, headers: headers), bodyStart: boundary.upperBound)
        case .failure(let failure): return .rejected(failure.status)
        }
    }

    private struct Failure: Error {
        var status: Int
    }

    private static func body(of data: Data, after start: Int, request: ConnectorHttpRequest) -> ConnectorHttpParseResult {
        if request.headers["transfer-encoding"] != nil { return .rejected(status: 411) }
        guard let lengthText = request.headers["content-length"] else {
            return request.method == "POST" ? .rejected(status: 411) : .complete(request)
        }
        guard !lengthText.isEmpty, lengthText.count <= 9, lengthText.allSatisfy(\.isASCII), lengthText.allSatisfy(\.isNumber),
            let length = Int(lengthText)
        else { return .rejected(status: 400) }
        guard length <= ConnectorLimits.maximumBodyBytes else { return .rejected(status: 413) }
        guard data.endIndex - start >= length else { return .incomplete }
        var complete = request
        complete.body = Data(data[start..<start + length])
        return .complete(complete)
    }

    private static func requestLine(_ line: String) -> Result<(method: String, path: String), Failure> {
        let parts = line.split(separator: " ", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 3 else { return .failure(Failure(status: 400)) }
        let method = parts[0]
        let target = parts[1]
        guard !method.isEmpty, method.count <= 16, method.allSatisfy({ $0.isASCII && $0.isUppercase }) else { return .failure(Failure(status: 400)) }
        guard target.hasPrefix("/"), target.count <= ConnectorLimits.maximumTargetLength else { return .failure(Failure(status: 400)) }
        guard parts[2] == "HTTP/1.1" else { return .failure(Failure(status: parts[2].hasPrefix("HTTP/") ? 505 : 400)) }
        return .success((method, String(target.prefix { $0 != "?" && $0 != "#" })))
    }

    private static func headerFields(_ lines: [String]) -> Result<[String: String], Failure> {
        guard lines.count <= ConnectorLimits.maximumHeaderCount else { return .failure(Failure(status: 431)) }
        var headers: [String: String] = [:]
        for line in lines {
            guard let colon = line.firstIndex(of: ":") else { return .failure(Failure(status: 400)) }
            let name = String(line[line.startIndex..<colon])
            guard !name.isEmpty, name.allSatisfy({ tokenCharacters.contains($0) }) else { return .failure(Failure(status: 400)) }
            let value = line[line.index(after: colon)...].trimmingCharacters(in: CharacterSet(charactersIn: " \t"))
            guard headers.updateValue(value, forKey: name.lowercased()) == nil else { return .failure(Failure(status: 400)) }
        }
        return .success(headers)
    }

    private static func hasControlCharacter(_ head: String) -> Bool {
        let stripped = head.replacingOccurrences(of: "\r\n", with: "")
        return stripped.unicodeScalars.contains { scalar in
            (scalar.value < 0x20 && scalar != "\t") || scalar.value == 0x7F
        }
    }
}
