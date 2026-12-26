import Foundation

@MainActor
public final class VoiceControlPreferences {
    public static let idleLimitKey = "voiceControlIdleMinutes"
    public static let defaultIdleMinutes = 5
    public static let idleMinutesRange = 1...30

    private let userDefaults: UserDefaults

    public init(userDefaults: UserDefaults) {
        self.userDefaults = userDefaults
    }

    public var idleLimit: Duration {
        let stored = userDefaults.object(forKey: Self.idleLimitKey) as? Int ?? Self.defaultIdleMinutes
        let range = Self.idleMinutesRange
        return .seconds(60 * min(max(stored, range.lowerBound), range.upperBound))
    }
}
