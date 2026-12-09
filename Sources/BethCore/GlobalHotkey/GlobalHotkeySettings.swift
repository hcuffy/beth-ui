import Foundation
import Observation

@MainActor
@Observable
public final class GlobalHotkeySettings {
    private static let enabledKey = "globalHotkeyEnabled"

    @ObservationIgnored private let userDefaults: UserDefaults
    @ObservationIgnored private let store: GlobalHotkeyCombinationStore

    public var isEnabled: Bool {
        didSet { userDefaults.set(isEnabled, forKey: Self.enabledKey) }
    }

    public var combination: GlobalHotkeyCombination? {
        didSet { store.save(combination) }
    }

    public var matchingPreset: GlobalHotkeyChoice? {
        GlobalHotkeyChoice.allCases.first { $0.combination == combination }
    }

    public init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
        let store = GlobalHotkeyCombinationStore(userDefaults: userDefaults)
        self.store = store
        isEnabled = userDefaults.bool(forKey: Self.enabledKey)
        combination = store.load()
    }
}
