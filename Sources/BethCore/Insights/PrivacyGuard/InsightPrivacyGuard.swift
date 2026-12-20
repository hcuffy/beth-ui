import Synchronization

public enum InsightPrivacyGuard {
    private static let storage = Mutex(PrivacyGuardConfiguration.standard)

    public static var current: PrivacyGuardConfiguration {
        storage.withLock { $0 }
    }

    public static func apply(_ configuration: PrivacyGuardConfiguration) {
        storage.withLock { $0 = configuration }
    }
}
