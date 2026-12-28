import Foundation

public enum UpdateState: Equatable, Sendable {
    case idle
    case checking
    case upToDate
    case available(UpdateRelease)
    case downloading(UpdateRelease, progress: Double)
    case ready(UpdateRelease)
    case installing(UpdateRelease)
    case failed(message: String, release: UpdateRelease?)

    public var release: UpdateRelease? {
        switch self {
        case .available(let release), .downloading(let release, _), .ready(let release), .installing(let release): release
        case .failed(_, let release): release
        case .idle, .checking, .upToDate: nil
        }
    }

    public var isBusy: Bool {
        switch self {
        case .checking, .downloading, .installing: true
        case .idle, .upToDate, .available, .ready, .failed: false
        }
    }
}

public struct UpdateDependencies: Sendable {
    public let source: UpdateSource
    public let network: any UpdateNetwork
    public let runner: any CommandRunner
    public let workDirectory: URL
    public let now: @Sendable () -> Date
    public var supervisor: FeatureSupervisor?
    public var verifySignature: @Sendable (URL) -> Bool = { BundleCheck.hasValidSignature(app: $0) }
    public var sleep: @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }

    public init(
        source: UpdateSource, network: any UpdateNetwork, runner: any CommandRunner, workDirectory: URL,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.source = source
        self.network = network
        self.runner = runner
        self.workDirectory = workDirectory
        self.now = now
    }

    public static func live(support: BethSupportPaths) -> UpdateDependencies {
        let source = UpdateSource.running()
        let version = source.currentVersion.map(String.init(describing:)) ?? "unknown"
        return UpdateDependencies(
            source: source,
            network: HardenedUpdateNetwork(userAgent: "Beth-Updater/\(version)"),
            runner: ProcessCommandRunner(timeout: 300),
            workDirectory: URL(fileURLWithPath: support.updates, isDirectory: true)
        )
    }
}
