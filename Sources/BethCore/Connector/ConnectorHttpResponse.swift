import Foundation

public struct ConnectorHttpResponse: Equatable, Sendable {
    public var status: Int
    public var headers: [String: String]
    public var body: Data

    public init(status: Int, headers: [String: String] = [:], body: Data = Data()) {
        self.status = status
        self.headers = headers
        self.body = body
    }

    public static func json(status: Int = 200, body: Data, headers: [String: String] = [:]) -> ConnectorHttpResponse {
        var merged = headers
        merged["Content-Type"] = "application/json"
        return ConnectorHttpResponse(status: status, headers: merged, body: body)
    }

    public static func empty(status: Int, headers: [String: String] = [:]) -> ConnectorHttpResponse {
        ConnectorHttpResponse(status: status, headers: headers)
    }

    public func serialized() -> Data {
        var lines = ["HTTP/1.1 \(status) \(Self.reason(for: status))"]
        var all = headers
        all["Content-Length"] = String(body.count)
        all["Connection"] = "close"
        for name in all.keys.sorted() {
            lines.append("\(name): \(all[name] ?? "")")
        }
        var data = Data((lines.joined(separator: "\r\n") + "\r\n\r\n").utf8)
        data.append(body)
        return data
    }

    static func reason(for status: Int) -> String {
        switch status {
        case 200: "OK"
        case 202: "Accepted"
        case 400: "Bad Request"
        case 401: "Unauthorized"
        case 403: "Forbidden"
        case 404: "Not Found"
        case 405: "Method Not Allowed"
        case 408: "Request Timeout"
        case 411: "Length Required"
        case 413: "Payload Too Large"
        case 429: "Too Many Requests"
        case 431: "Request Header Fields Too Large"
        case 503: "Service Unavailable"
        case 505: "HTTP Version Not Supported"
        default: "Error"
        }
    }
}
