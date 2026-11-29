import Foundation

public enum SeverityLevel: Int, Sendable, Comparable, CaseIterable {
    case green
    case yellow
    case orange
    case red

    public static func < (left: SeverityLevel, right: SeverityLevel) -> Bool {
        left.rawValue < right.rawValue
    }
}

public struct MenuBarSeverity: Sendable, Equatable {
    public static let saturatingCount = 3

    public let level: SeverityLevel
    public let intensity: Double
    public let accessibilityLabel: String

    public init(counts: [AgentStatus: Int]) {
        let permission = max(counts[.needsPermission] ?? 0, 0)
        let waiting = max(counts[.waitingForReply] ?? 0, 0)
        let done = max(counts[.doneUnseen] ?? 0, 0)
        let (level, count) = Self.dominant(permission: permission, waiting: waiting, done: done)
        self.level = level
        self.intensity = Self.intensity(level: level, count: count)
        self.accessibilityLabel = Self.label(permission: permission, waiting: waiting, done: done)
    }

    private static func dominant(permission: Int, waiting: Int, done: Int) -> (SeverityLevel, Int) {
        if permission > 0 { return (.red, permission) }
        if waiting > 0 { return (.orange, waiting) }
        if done > 0 { return (.yellow, done) }
        return (.green, 0)
    }

    private static func intensity(level: SeverityLevel, count: Int) -> Double {
        guard level != .green else { return 0.5 }
        let progress = Double(min(count, saturatingCount) - 1) / Double(saturatingCount - 1)
        let floor = level == .red ? 0.8 : 0.4
        return floor + (1 - floor) * progress
    }

    private static func label(permission: Int, waiting: Int, done: Int) -> String {
        var parts: [String] = []
        if permission > 0 { parts.append("\(permission) need permission") }
        if waiting > 0 { parts.append("\(waiting) waiting for a reply") }
        if done > 0 { parts.append("\(done) done") }
        return parts.isEmpty ? "Beth: nothing needs you" : "Beth: " + parts.joined(separator: ", ")
    }
}
