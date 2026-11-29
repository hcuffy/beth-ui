import Foundation

public enum HelperCodec {
    private static let newline = UInt8(ascii: "\n")

    public static func encode(_ request: HelperRequest) throws(HelperError) -> Data {
        guard var data = try? JSONEncoder().encode(request) else { throw .invalidRequest }
        data.append(newline)
        guard data.count <= HelperLimits.maximumRequestBytes else { throw .requestTooLarge }
        return data
    }

    public static func decodeRequest(_ data: Data) throws(HelperError) -> HelperRequest {
        guard data.count <= HelperLimits.maximumRequestBytes else { throw .requestTooLarge }
        guard let end = data.firstIndex(of: newline), data.index(after: end) == data.endIndex else { throw .invalidRequest }
        guard let request = try? JSONDecoder().decode(HelperRequest.self, from: data[data.startIndex..<end]) else { throw .invalidRequest }
        return request
    }

    public static func encode(_ response: HelperResponse) -> Data {
        var capped = response
        if let lines = response.lines { capped.lines = fit(lines) }
        let encoded = (try? JSONEncoder().encode(capped)) ?? Data()
        guard encoded.count <= HelperLimits.maximumResponseBytes else {
            return (try? JSONEncoder().encode(HelperResponse.failure("The answer is too large."))) ?? Data()
        }
        return encoded
    }

    public static func decodeResponse(_ data: Data) -> HelperResponse? {
        guard data.count <= HelperLimits.maximumResponseBytes else { return nil }
        let trimmed = data.last == newline ? data.dropLast() : data[...]
        return try? JSONDecoder().decode(HelperResponse.self, from: trimmed)
    }

    private static func fit(_ lines: [String]) -> [String] {
        let budget = HelperLimits.maximumResponseBytes - 1024
        var used = 0
        var kept: [String] = []
        for line in lines {
            let cost = line.utf8.count * 6 + 4
            guard used + cost <= budget else {
                kept.append("… \(lines.count - kept.count) more lines not shown")
                break
            }
            used += cost
            kept.append(line)
        }
        return kept
    }
}
