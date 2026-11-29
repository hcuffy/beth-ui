import Foundation
import Observation

@MainActor
@Observable
public final class GlobalHotkeySettings {
    private static let enabledKey = "globalHotkeyEnabled"
    private static let choiceKey = "globalHotkeyChoice"

    @ObservationIgnored private let userDefaults: UserDefaults

    public var isEnabled: Bool {
        didSet { userDefaults.set(isEnabled, forKey: Self.enabledKey) }
    }

    public var choice: GlobalHotkeyChoice {
        didSet { userDefaults.set(choice.rawValue, forKey: Self.choiceKey) }
    }

    public init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
        isEnabled = userDefaults.bool(forKey: Self.enabledKey)
        choice = userDefaults.string(forKey: Self.choiceKey).flatMap(GlobalHotkeyChoice.init(rawValue:)) ?? .optionSpace
    }
}
