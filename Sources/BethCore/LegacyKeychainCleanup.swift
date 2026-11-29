import Foundation

public enum LegacyKeychainCleanup {
    public static let notionAccount = "integration.notion"
    public static let doneKey = "legacyNotionTokenRemoved"

    public static func removeNotionToken(secretStore: any SecretStore, userDefaults: UserDefaults = .standard) {
        guard !userDefaults.bool(forKey: doneKey) else { return }
        do {
            try secretStore.deleteSecret(account: notionAccount)
            userDefaults.set(true, forKey: doneKey)
        } catch {
            return
        }
    }
}
