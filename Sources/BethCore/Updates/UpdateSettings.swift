import Foundation
import Observation

@MainActor
@Observable
public final class UpdateSettings {
    public static let checkInterval: TimeInterval = 24 * 60 * 60

    private static let channelKey = "updateChannel"
    private static let checksKey = "updateChecksAutomatically"
    private static let installsKey = "updateInstallsAutomatically"
    private static let lastCheckKey = "updateLastCheckDate"
    private static let skippedKey = "updateSkippedVersion"
    private static let notifiedKey = "updateNotifiedVersion"

    @ObservationIgnored private let userDefaults: UserDefaults

    public var channel: UpdateChannel {
        didSet { userDefaults.set(channel.rawValue, forKey: Self.channelKey) }
    }

    public var checksAutomatically: Bool {
        didSet { userDefaults.set(checksAutomatically, forKey: Self.checksKey) }
    }

    public var installsAutomatically: Bool {
        didSet { userDefaults.set(installsAutomatically, forKey: Self.installsKey) }
    }

    public var lastCheckDate: Date? {
        didSet { userDefaults.set(lastCheckDate, forKey: Self.lastCheckKey) }
    }

    public var skippedVersion: String? {
        didSet { userDefaults.set(skippedVersion, forKey: Self.skippedKey) }
    }

    public var notifiedVersion: String? {
        didSet { userDefaults.set(notifiedVersion, forKey: Self.notifiedKey) }
    }

    public init(userDefaults: UserDefaults = .standard, currentVersion: AppVersion? = UpdateSource.running().currentVersion) {
        self.userDefaults = userDefaults
        let stored = userDefaults.string(forKey: Self.channelKey).flatMap(UpdateChannel.init)
        channel = stored ?? (currentVersion?.isPrerelease == true ? .beta : .stable)
        checksAutomatically = userDefaults.object(forKey: Self.checksKey) as? Bool ?? true
        installsAutomatically = userDefaults.object(forKey: Self.installsKey) as? Bool ?? false
        lastCheckDate = userDefaults.object(forKey: Self.lastCheckKey) as? Date
        skippedVersion = userDefaults.string(forKey: Self.skippedKey)
        notifiedVersion = userDefaults.string(forKey: Self.notifiedKey)
    }

    public func isCheckDue(at now: Date) -> Bool {
        guard let lastCheckDate else { return true }
        return now.timeIntervalSince(lastCheckDate) >= Self.checkInterval || lastCheckDate > now
    }
}
