public enum LaunchMode: Equatable, Sendable {
    case normal
    case safe
    case minimal(promptReset: Bool)
}

public struct LaunchDecision: Equatable, Sendable {
    public let mode: LaunchMode
    public let quarantinedFeatures: Set<FeatureId>
    public let uncleanStreak: Int
    public let latestCrash: CrashSummary?
}

public enum LaunchVerdict {
    public static func decide(records: [LaunchRecord], crashes: [CrashSummary]) -> LaunchDecision {
        let failedStarts = records.reversed().prefix { record in
            if case .starting = record.phase { true } else { false }
        }
        let crash = records.last.flatMap { latestCrash(in: crashes, during: $0) }
        var quarantined = Set(failedStarts.compactMap { breadcrumb(of: $0) })
        if records.last.flatMap({ breadcrumb(of: $0) }) == nil, let attributed = crash?.attributedFeature {
            quarantined.insert(attributed)
        }
        return LaunchDecision(
            mode: mode(forStreak: failedStarts.count), quarantinedFeatures: quarantined, uncleanStreak: failedStarts.count,
            latestCrash: crash)
    }

    private static func mode(forStreak streak: Int) -> LaunchMode {
        switch streak {
        case ..<2: .normal
        case 2: .safe
        case 3: .minimal(promptReset: false)
        default: .minimal(promptReset: true)
        }
    }

    private static func breadcrumb(of record: LaunchRecord) -> FeatureId? {
        guard case .starting(let feature) = record.phase else { return nil }
        return feature
    }

    private static func latestCrash(in crashes: [CrashSummary], during record: LaunchRecord) -> CrashSummary? {
        guard record.phase != .exitedCleanly else { return nil }
        return crashes.filter { $0.timestamp >= record.startedAt }.max { $0.timestamp < $1.timestamp }
    }
}
