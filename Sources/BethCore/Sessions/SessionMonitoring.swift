import Foundation

public struct SessionMonitoring: Sendable, Equatable {
    public var watchesProcesses: Bool
    public var usesHerdr: Bool

    public init(watchesProcesses: Bool, usesHerdr: Bool) {
        self.watchesProcesses = watchesProcesses
        self.usesHerdr = usesHerdr
    }

    public static let all = SessionMonitoring(watchesProcesses: true, usesHerdr: true)
}
