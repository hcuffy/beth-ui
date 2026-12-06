import Foundation
import Observation

public enum UninstallPhase: Sendable, Equatable {
    case idle
    case checkingSessions
    case sessionWarning
    case confirming
    case running
    case finished(UninstallReport)
}

public struct UninstallDependencies: Sendable {
    public let environment: UninstallEnvironment
    public let system: any UninstallSystem
    public let hasRunningClaudeSession: @Sendable () async -> Bool

    public init(
        environment: UninstallEnvironment, system: any UninstallSystem, hasRunningClaudeSession: @escaping @Sendable () async -> Bool
    ) {
        self.environment = environment
        self.system = system
        self.hasRunningClaudeSession = hasRunningClaudeSession
    }
}

@MainActor
@Observable
public final class UninstallModel {
    public private(set) var phase: UninstallPhase = .idle
    public private(set) var items: [UninstallItem] = []
    public var selection: Set<UninstallItemKind> = []

    @ObservationIgnored private let dependencies: UninstallDependencies

    public init(dependencies: UninstallDependencies) {
        self.dependencies = dependencies
    }

    public func begin() async {
        guard phase == .idle else { return }
        phase = .checkingSessions
        if await dependencies.hasRunningClaudeSession() {
            phase = .sessionWarning
        } else {
            prepareConfirmation()
        }
    }

    public func continueDespiteRunningSession() {
        guard phase == .sessionWarning else { return }
        prepareConfirmation()
    }

    public func cancel() {
        guard phase == .sessionWarning || phase == .confirming else { return }
        phase = .idle
        items = []
        selection = []
    }

    public func isSelected(_ kind: UninstallItemKind) -> Bool {
        selection.contains(kind)
    }

    public func setSelected(_ kind: UninstallItemKind, to isSelected: Bool) {
        if isSelected { selection.insert(kind) } else { selection.remove(kind) }
    }

    public func confirm() async {
        guard phase == .confirming else { return }
        phase = .running
        let uninstaller = Uninstaller(environment: dependencies.environment, system: dependencies.system)
        let report = await uninstaller.run(items, selection: selection)
        phase = .finished(report)
    }

    private func prepareConfirmation() {
        items = UninstallInventory(environment: dependencies.environment, system: dependencies.system).items()
        selection = Set(items.map(\.kind))
        phase = .confirming
    }
}
