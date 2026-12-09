import Foundation

extension AppSettings {
    static func migrate(_ userDefaults: UserDefaults) {
        guard userDefaults.integer(forKey: settingsVersionKey) < currentSettingsVersion else { return }
        userDefaults.set(false, forKey: aiResolveEnabledKey)
        userDefaults.removeObject(forKey: "aiResolveNoticeShown")
        userDefaults.set(currentSettingsVersion, forKey: settingsVersionKey)
    }
}
