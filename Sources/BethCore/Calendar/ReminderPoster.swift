import Foundation

public struct PendingReminder: Equatable, Sendable {
    public let key: String
    public let title: String
    public let body: String
    public let joinUrl: URL?
    public let isTimeSensitive: Bool
}

@MainActor
public protocol ReminderPoster {
    func post(_ reminder: PendingReminder)
    func withdraw(keys: [String])
}
