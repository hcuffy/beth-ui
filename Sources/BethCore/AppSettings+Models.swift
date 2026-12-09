import Foundation

extension AppSettings {
    public func modelId(for role: ModelRole) -> String? {
        modelIds[role]
    }

    @discardableResult
    public func setModelId(_ modelId: String?, for role: ModelRole) -> Bool {
        guard let modelId else {
            modelIds[role] = nil
            userDefaults.removeObject(forKey: Self.modelKeyPrefix + role.rawValue)
            return true
        }
        guard ClaudeModel.isValidIdentifier(modelId) else { return false }
        modelIds[role] = modelId
        userDefaults.set(modelId, forKey: Self.modelKeyPrefix + role.rawValue)
        return true
    }

    public func resetModelIds() {
        for role in ModelRole.allCases {
            setModelId(nil, for: role)
        }
    }

    static func loadModelIds(from userDefaults: UserDefaults) -> [ModelRole: String] {
        var loaded: [ModelRole: String] = [:]
        for role in ModelRole.allCases {
            guard let stored = userDefaults.string(forKey: modelKeyPrefix + role.rawValue), ClaudeModel.isValidIdentifier(stored) else {
                continue
            }
            loaded[role] = stored
        }
        return loaded
    }

    static func migrateModelKeys(in userDefaults: UserDefaults) {
        for (legacyName, role) in ModelRole.legacyKeyNames {
            let legacyKey = modelKeyPrefix + legacyName
            guard let stored = userDefaults.string(forKey: legacyKey) else { continue }
            userDefaults.removeObject(forKey: legacyKey)
            let isUserChoice = stored != ModelRole.legacyDefaultModelIds[legacyName] && ClaudeModel.isValidIdentifier(stored)
            guard isUserChoice, userDefaults.string(forKey: modelKeyPrefix + role.rawValue) == nil else { continue }
            userDefaults.set(stored, forKey: modelKeyPrefix + role.rawValue)
        }
        for name in ModelRole.removedKeyNames {
            userDefaults.removeObject(forKey: modelKeyPrefix + name)
        }
    }
}
