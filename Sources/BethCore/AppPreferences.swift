import Foundation

@MainActor
public final class AppPreferences {
    public let agents: AgentPreferences
    public let projects: ProjectPreferences
    public let git: GitPreferences
    public let display: DisplayPreferences

    public init(userDefaults: UserDefaults) {
        agents = AgentPreferences(userDefaults: userDefaults)
        projects = ProjectPreferences(userDefaults: userDefaults)
        git = GitPreferences(userDefaults: userDefaults)
        display = DisplayPreferences(userDefaults: userDefaults)
    }
}
