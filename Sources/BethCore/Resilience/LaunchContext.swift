public struct LaunchContext: Equatable, Sendable {
    public static let launchArgument = "--safe-mode"
    private static let allowedInSafeMode: Set<FeatureId> = [.updates, .sessions, .projects, .helper, .terminal, .hotkey]
    private static let allowedInMinimalMode: Set<FeatureId> = [.updates, .terminal]

    public let mode: LaunchMode
    public let quarantinedFeatures: Set<FeatureId>
    public let uncleanStreak: Int
    public var didResetFail: Bool

    public init(decision: LaunchDecision, isSafeModeRequested: Bool = false, didResetFail: Bool = false) {
        mode = isSafeModeRequested && decision.mode == .normal ? .safe : decision.mode
        quarantinedFeatures = decision.quarantinedFeatures
        uncleanStreak = decision.uncleanStreak
        self.didResetFail = didResetFail
    }

    public static func isSafeModeRequested(arguments: [String], isShiftHeld: Bool) -> Bool {
        isShiftHeld || arguments.contains(launchArgument)
    }

    public var suggestsReset: Bool { mode == .minimal(promptReset: true) }

    public func allows(_ feature: FeatureId) -> Bool {
        guard !quarantinedFeatures.contains(feature) else { return false }
        return switch mode {
        case .normal: true
        case .safe: Self.allowedInSafeMode.contains(feature)
        case .minimal: Self.allowedInMinimalMode.contains(feature)
        }
    }

    public func headline(paused: [FeatureId]) -> String {
        let list = paused.map(\.title).joined(separator: ", ")
        guard mode != .normal else { return "Beth paused \(list) because it quit while that was starting." }
        let reason = uncleanStreak >= 2 ? ": it quit \(uncleanStreak) times while starting" : ""
        return "Beth started in Safe Mode\(reason). Paused: \(list)."
    }

    public func report(paused: [FeatureId], appVersion: String, osVersion: String) -> String {
        let modeName =
            switch mode {
            case .normal: "normal"
            case .safe: "safe"
            case .minimal: "minimal"
            }
        let quarantined = FeatureId.allCases.filter(quarantinedFeatures.contains)
        return [
            "Beth launch report",
            "Beth: \(appVersion)",
            "macOS: \(osVersion)",
            "Mode: \(modeName)",
            "Failed starts in a row: \(uncleanStreak)",
            "Paused: \(paused.map(\.title).joined(separator: ", "))",
            "Quit while starting: \(quarantined.map(\.title).joined(separator: ", "))",
        ]
        .joined(separator: "\n")
    }
}
