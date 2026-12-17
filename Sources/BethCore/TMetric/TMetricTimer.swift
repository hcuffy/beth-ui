import Foundation

public struct TMetricTimer: Equatable, Sendable {
    public var taskName: String
    public var projectName: String?
    public var startTime: Date?

    public init(taskName: String, projectName: String? = nil, startTime: Date? = nil) {
        self.taskName = taskName
        self.projectName = projectName
        self.startTime = startTime
    }

    public func elapsedText(now: Date = Date()) -> String? {
        guard let startTime else { return nil }
        let minutes = max(0, Int(now.timeIntervalSince(startTime) / 60))
        return String(format: "%d:%02d", minutes / 60, minutes % 60)
    }

    public func menuBarLine(now: Date = Date()) -> String {
        guard let elapsed = elapsedText(now: now) else { return "Timer: \(taskName)" }
        return "Timer: \(taskName) · \(elapsed)"
    }
}

public enum TMetricError: Error, Equatable, Sendable {
    case unreadableOutput

    public var message: String {
        "The TMetric server answered in a format Beth does not understand."
    }
}

public enum TMetricTimerParser {
    public static let placeholderTaskName = "No task"
    private static let noTimerPhrases = ["no active timer", "no timer", "no running timer", "not running", "no time entry"]

    public static func parse(_ text: String) throws(TMetricError) -> TMetricTimer? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || trimmed.lowercased() == "null" { return nil }
        if let data = trimmed.data(using: .utf8), let object = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) {
            return try fromJson(object)
        }
        return try fromPlainText(trimmed)
    }

    private static func fromJson(_ object: Any) throws(TMetricError) -> TMetricTimer? {
        if object is NSNull { return nil }
        guard let dictionary = object as? [String: Any] else { throw .unreadableOutput }
        if dictionary["running"] as? Bool == false { return nil }
        let entry: [String: Any]
        if let timer = dictionary["timer"] {
            if timer is NSNull { return nil }
            guard let nested = timer as? [String: Any] else { throw .unreadableOutput }
            entry = nested
        } else {
            entry = dictionary
        }
        if let end = entry["endTime"], !(end is NSNull) { return nil }
        let taskName = name(in: entry["task"]) ?? nonEmpty(entry["note"] as? String) ?? nonEmpty(entry["taskName"] as? String)
        let projectName = name(in: entry["project"]) ?? nonEmpty(entry["projectName"] as? String)
        let start = (entry["startTime"] as? String).flatMap(parseDate)
        guard taskName != nil || projectName != nil || start != nil else { throw .unreadableOutput }
        return TMetricTimer(taskName: taskName ?? placeholderTaskName, projectName: projectName, startTime: start)
    }

    private static func fromPlainText(_ text: String) throws(TMetricError) -> TMetricTimer? {
        let lowered = text.lowercased()
        if noTimerPhrases.contains(where: { lowered.contains($0) }) { return nil }
        var fields: [String: String] = [:]
        for line in text.split(separator: "\n") {
            let parts = line.split(separator: ":", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            if parts.count == 2, !parts[1].isEmpty { fields[parts[0].lowercased()] = parts[1] }
        }
        guard let task = fields["task"] ?? fields["note"] else { throw .unreadableOutput }
        let start = (fields["started"] ?? fields["start"] ?? fields["start time"]).flatMap(parseDate)
        return TMetricTimer(taskName: task, projectName: fields["project"], startTime: start)
    }

    private static func name(in value: Any?) -> String? {
        nonEmpty((value as? [String: Any])?["name"] as? String)
    }

    private static func nonEmpty(_ text: String?) -> String? {
        guard let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
        return trimmed
    }

    public static func parseDate(_ text: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = formatter.date(from: text) { return date }
        formatter.formatOptions = [.withInternetDateTime]
        if let date = formatter.date(from: text) { return date }
        formatter.formatOptions = [.withFullDate, .withTime, .withColonSeparatorInTime]
        formatter.timeZone = .current
        return formatter.date(from: text)
    }
}

public struct TMetricService: Sendable {
    public static let activeTimerTool = "tmetric_get_active_timer"
    public static let startTimerTool = "tmetric_start_timer"
    public static let stopTimerTool = "tmetric_stop_timer"

    private let client: any McpToolClient

    public init(client: any McpToolClient) {
        self.client = client
    }

    public func connect() async throws -> McpServerSummary {
        try await client.connect()
    }

    public func activeTimer() async throws -> TMetricTimer? {
        let text = try await client.callTool(McpToolCall(name: Self.activeTimerTool, isSafeToRetry: true))
        return try TMetricTimerParser.parse(text)
    }

    public func startTimer(note: String) async throws {
        _ = try await client.callTool(McpToolCall(name: Self.startTimerTool, arguments: ["note": note]))
    }

    public func stopTimer() async throws {
        _ = try await client.callTool(McpToolCall(name: Self.stopTimerTool))
    }
}
