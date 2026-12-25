import Foundation

public enum TMetricConnectionState: Equatable, Sendable {
    case notLinked
    case serverMissing
    case needsConfirmation(commandLine: String)
    case idle
    case connecting
    case connected(toolCount: Int)
    case failed(message: String)
}

public struct TMetricStoreDependencies: Sendable {
    public var tester: CustomAccountTester
    public var makeClient: @Sendable (McpLaunchSpec) -> any McpToolClient
    public var pollInterval: Duration
    public var isAllowed: @MainActor @Sendable () -> Bool = { true }
    public var supervisor: FeatureSupervisor?
    public var sleep: @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }

    public static let defaultPollInterval: Duration = .seconds(60)

    public init(
        tester: CustomAccountTester, makeClient: @escaping @Sendable (McpLaunchSpec) -> any McpToolClient,
        pollInterval: Duration = TMetricStoreDependencies.defaultPollInterval
    ) {
        self.tester = tester
        self.makeClient = makeClient
        self.pollInterval = pollInterval
    }
}

public enum TMetricStartResult: Equatable, Sendable {
    case started
    case stoppedOnly
    case failed

    public var notice: String {
        switch self {
        case .started: "Timer started."
        case .stoppedOnly: "The old timer stopped, but the new one did not start."
        case .failed: "The timer did not start."
        }
    }
}
