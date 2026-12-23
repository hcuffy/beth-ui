import Foundation

enum MetricKitCallStack {
    static func frames(from tree: Any?, limit: Int, depth: Int) -> [String] {
        guard let stacks = ((tree as? [String: Any])?["callStacks"] as? [Any])?.compactMap({ $0 as? [String: Any] }) else { return [] }
        let stack = stacks.first { ($0["threadAttributed"] as? Bool) == true } ?? stacks.first
        guard let roots = stack?["callStackRootFrames"] as? [Any] else { return [] }
        var result: [String] = []
        var level = roots.compactMap { $0 as? [String: Any] }
        while let frame = heaviest(level), result.count < limit, result.count < depth {
            result.append(description(of: frame))
            level = (frame["subFrames"] as? [Any])?.compactMap { $0 as? [String: Any] } ?? []
        }
        return result
    }

    private static func heaviest(_ frames: [[String: Any]]) -> [String: Any]? {
        frames.max { weight($0) < weight($1) }
    }

    private static func weight(_ frame: [String: Any]) -> Int {
        (frame["sampleCount"] as? NSNumber)?.intValue ?? 0
    }

    private static func description(of frame: [String: Any]) -> String {
        let name = (frame["binaryName"] as? String) ?? "unknown"
        let offset = (frame["offsetIntoBinaryTextSegment"] as? NSNumber)?.intValue
        return offset.map { "\(name) +\($0)" } ?? name
    }
}

enum MetricKitTimestamp {
    static func date(_ value: Any?, in timeZone: TimeZone) -> Date? {
        guard let text = value as? String else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        let formats = ["yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd HH:mm:ss Z", "yyyy-MM-dd'T'HH:mm:ssZ", "yyyy-MM-dd'T'HH:mm:ss.SSSZ"]
        for format in formats {
            formatter.dateFormat = format
            if let date = formatter.date(from: text) { return date }
        }
        return nil
    }
}

enum MetricKitMeasurement {
    static func text(_ value: Any?) -> String {
        guard let raw = (value as? String) ?? (value as? NSNumber)?.stringValue else { return "" }
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: " .,%"))
        let trimmed = raw.trimmingCharacters(in: .whitespaces)
        let isPlain = trimmed.unicodeScalars.allSatisfy { allowed.contains($0) }
        return isPlain && trimmed.count <= 40 ? trimmed : ""
    }

    static func seconds(_ value: Any?) -> Double? {
        let raw = text(value)
        let parts = raw.split(separator: " ")
        guard let number = parts.first.flatMap({ Double($0) }), number.isFinite, number >= 0 else { return nil }
        switch parts.dropFirst().first?.lowercased() {
        case nil, "s", "sec", "secs", "seconds": return number
        case "ms", "msec", "milliseconds": return number / 1000
        case "min", "mins", "minutes": return number * 60
        default: return nil
        }
    }
}
