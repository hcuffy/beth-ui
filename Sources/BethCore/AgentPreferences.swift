import Foundation
import Observation

@MainActor
@Observable
public final class AgentPreferences {
    private static let terminalKey = "agentTerminalApp"
    private static let editorKey = "agentEditorApp"
    private static let herdrKey = "agentUsesHerdr"
    private static let watchKey = "agentWatchesSessions"

    @ObservationIgnored private let userDefaults: UserDefaults

    public var terminalChoice: AppChoice {
        didSet { save(terminalChoice.storageValue, forKey: Self.terminalKey) }
    }

    public var editorChoice: AppChoice {
        didSet { save(editorChoice.storageValue, forKey: Self.editorKey) }
    }

    public var watchesSessions: Bool {
        didSet { userDefaults.set(watchesSessions, forKey: Self.watchKey) }
    }

    public private(set) var herdrOverride: Bool?

    public init(userDefaults: UserDefaults) {
        self.userDefaults = userDefaults
        terminalChoice = AppChoice(storageValue: userDefaults.string(forKey: Self.terminalKey))
        editorChoice = AppChoice(storageValue: userDefaults.string(forKey: Self.editorKey))
        watchesSessions = userDefaults.object(forKey: Self.watchKey) as? Bool ?? true
        herdrOverride = userDefaults.object(forKey: Self.herdrKey) as? Bool
    }

    public func usesHerdr(isInstalled: Bool) -> Bool {
        isInstalled && (herdrOverride ?? true)
    }

    public func setUsesHerdr(_ value: Bool) {
        herdrOverride = value
        userDefaults.set(value, forKey: Self.herdrKey)
    }

    public func monitoring(isHerdrInstalled: Bool) -> SessionMonitoring {
        SessionMonitoring(watchesProcesses: watchesSessions, usesHerdr: watchesSessions && usesHerdr(isInstalled: isHerdrInstalled))
    }

    private func save(_ value: String?, forKey key: String) {
        if let value { userDefaults.set(value, forKey: key) } else { userDefaults.removeObject(forKey: key) }
    }
}
