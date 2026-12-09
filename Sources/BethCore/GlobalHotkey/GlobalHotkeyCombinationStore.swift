import Foundation

public struct GlobalHotkeyCombinationStore {
    private static let keyCodeKey = "globalHotkeyKeyCode"
    private static let modifiersKey = "globalHotkeyModifiers"
    private static let clearedKey = "globalHotkeyCleared"
    private static let legacyChoiceKey = "globalHotkeyChoice"

    private let userDefaults: UserDefaults

    public init(userDefaults: UserDefaults) {
        self.userDefaults = userDefaults
    }

    public func load() -> GlobalHotkeyCombination? {
        if userDefaults.bool(forKey: Self.clearedKey) { return nil }
        if let stored = storedCombination() { return stored }
        let migrated = legacyChoice().combination
        save(migrated)
        return migrated
    }

    public func save(_ combination: GlobalHotkeyCombination?) {
        guard let combination else {
            userDefaults.set(true, forKey: Self.clearedKey)
            userDefaults.removeObject(forKey: Self.keyCodeKey)
            userDefaults.removeObject(forKey: Self.modifiersKey)
            return
        }
        userDefaults.removeObject(forKey: Self.clearedKey)
        userDefaults.set(Int(combination.keyCode), forKey: Self.keyCodeKey)
        userDefaults.set(Int(combination.modifiers), forKey: Self.modifiersKey)
    }

    private func storedCombination() -> GlobalHotkeyCombination? {
        guard let keyCode = userDefaults.object(forKey: Self.keyCodeKey) as? Int,
            let modifiers = userDefaults.object(forKey: Self.modifiersKey) as? Int,
            let keyCodeValue = UInt32(exactly: keyCode),
            let modifiersValue = UInt32(exactly: modifiers)
        else { return nil }
        return GlobalHotkeyCombination(keyCode: keyCodeValue, modifiers: modifiersValue)
    }

    private func legacyChoice() -> GlobalHotkeyChoice {
        userDefaults.string(forKey: Self.legacyChoiceKey).flatMap(GlobalHotkeyChoice.init(rawValue:)) ?? .optionSpace
    }
}
