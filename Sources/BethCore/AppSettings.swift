import Foundation
import Observation

@MainActor
@Observable
public final class AppSettings {
    public static let defaultGitlabBaseUrl = "https://gitlab.com"
    public static let defaultGithubBaseUrl = "https://github.com"
    public static let defaultProjectsFolderPath = ("~/Projects" as NSString).expandingTildeInPath
    public static let showDockIconKey = "showDockIcon"

    public static let notifyAgentKey = "notifyWhenAgentNeedsMe"
    public static let notifyTaskKey = "notifyWhenTaskAssigned"
    public static let notifySlackKey = "notifyOnSlack"
    public static let focusAutoReplyKey = "focusAutoReplyEnabled"
    private static let focusIncludesTaskNameKey = "focusIncludesTaskName"
    private static let focusSpeaksRemindersKey = "focusSpeaksReminders"
    private static let voiceEnabledKey = "voiceEnabled"
    private static let pushToTalkKeyKey = "pushToTalkKey"
    private static let voiceReleaseActionKey = "voiceReleaseAction"
    private static let speaksAlertsKey = "speaksAlerts"
    private static let quietHoursEnabledKey = "quietHoursEnabled"
    private static let quietHoursStartKey = "quietHoursStartMinute"
    private static let quietHoursEndKey = "quietHoursEndMinute"
    private static let mutedUntilKey = "notificationsMutedUntil"
    public static let notifyMcpWidgetKey = "notifyOnMcpWidgetChanges"
    public static let slackNotificationPreviewKey = "slackNotificationPreview"
    public static let aiResolveEnabledKey = "aiResolveEnabled"
    public static let settingsVersionKey = "settingsVersion"
    public static let currentSettingsVersion = 2
    public static let protectedBranchesKey = "protectedBranches"

    public static let calendarRemindersEnabledKey = "calendarRemindersEnabled"
    public static let calendarLeadMinutesKey = "calendarLeadMinutes"
    public static let calendarTimeSensitiveKey = "calendarTimeSensitive"
    public static let excludedCalendarIdsKey = "excludedCalendarIds"
    public static let calendarLeadMinuteOptions = [1, 2, 5, 10, 15]
    public static let defaultCalendarLeadMinutes = 5

    private static let projectsFolderKey = "projectsFolderPath"
    private static let gitlabBaseUrlKey = "gitlabBaseUrl"
    private static let githubBaseUrlKey = "githubBaseUrl"
    static let modelKeyPrefix = "modelId."
    private static let tmetricServerKey = "tmetricMcpServerId"
    private static let linearTeamRepositoriesKey = "linearTeamRepositories"
    private static let startTaskUsesWorktreeKey = "startTaskUsesWorktree"
    private static let startTaskLabelKey = "startTaskLabel"
    private static let startTaskOpensHerdrTabKey = "startTaskOpensHerdrTab"
    private static let startTaskLinearStateNameKey = "startTaskLinearStateName"
    private static let dismissedTaskSourceHintsKey = "dismissedTaskSourceHints"

    @ObservationIgnored let userDefaults: UserDefaults
    @ObservationIgnored public let connector: ConnectorSettings
    @ObservationIgnored public let insights: InsightsSettings
    @ObservationIgnored public let tasks: TaskSettings
    @ObservationIgnored public let focusReply: FocusReplySettings
    @ObservationIgnored public let alerts: SectionAlertSettings
    @ObservationIgnored public let ignoredProjects: IgnoredProjectSettings
    @ObservationIgnored public let preferences: AppPreferences

    public var projectsFolderPath: String {
        didSet { userDefaults.set(projectsFolderPath, forKey: Self.projectsFolderKey) }
    }

    public var gitlabBaseUrl: String {
        didSet { userDefaults.set(gitlabBaseUrl, forKey: Self.gitlabBaseUrlKey) }
    }

    public var githubBaseUrl: String {
        didSet { userDefaults.set(githubBaseUrl, forKey: Self.githubBaseUrlKey) }
    }

    public var showDockIcon: Bool {
        didSet { userDefaults.set(showDockIcon, forKey: Self.showDockIconKey) }
    }

    public var notifyWhenAgentNeedsMe: Bool {
        didSet { userDefaults.set(notifyWhenAgentNeedsMe, forKey: Self.notifyAgentKey) }
    }

    public var notifyWhenTaskAssigned: Bool {
        didSet { userDefaults.set(notifyWhenTaskAssigned, forKey: Self.notifyTaskKey) }
    }

    public var voiceEnabled: Bool {
        didSet { userDefaults.set(voiceEnabled, forKey: Self.voiceEnabledKey) }
    }

    public var pushToTalkKey: PushToTalkKey {
        didSet { userDefaults.set(pushToTalkKey.rawValue, forKey: Self.pushToTalkKeyKey) }
    }

    public var voiceReleaseAction: VoiceReleaseAction {
        didSet { userDefaults.set(voiceReleaseAction.rawValue, forKey: Self.voiceReleaseActionKey) }
    }

    public var speaksAlerts: Bool {
        didSet { userDefaults.set(speaksAlerts, forKey: Self.speaksAlertsKey) }
    }

    public var quietHoursEnabled: Bool {
        didSet { userDefaults.set(quietHoursEnabled, forKey: Self.quietHoursEnabledKey) }
    }

    public var quietHoursStartMinute: Int {
        didSet { userDefaults.set(quietHoursStartMinute, forKey: Self.quietHoursStartKey) }
    }

    public var quietHoursEndMinute: Int {
        didSet { userDefaults.set(quietHoursEndMinute, forKey: Self.quietHoursEndKey) }
    }

    public var mutedUntil: Date? {
        didSet { userDefaults.set(mutedUntil, forKey: Self.mutedUntilKey) }
    }

    public var quietHours: QuietHours {
        QuietHours(isEnabled: quietHoursEnabled, startMinute: quietHoursStartMinute, endMinute: quietHoursEndMinute, mutedUntil: mutedUntil)
    }

    public var notifyOnSlack: Bool {
        didSet { userDefaults.set(notifyOnSlack, forKey: Self.notifySlackKey) }
    }

    public var focusAutoReplyEnabled: Bool {
        didSet { userDefaults.set(focusAutoReplyEnabled, forKey: Self.focusAutoReplyKey) }
    }

    public var focusIncludesTaskName: Bool {
        didSet { userDefaults.set(focusIncludesTaskName, forKey: Self.focusIncludesTaskNameKey) }
    }

    public var focusSpeaksReminders: Bool {
        didSet { userDefaults.set(focusSpeaksReminders, forKey: Self.focusSpeaksRemindersKey) }
    }

    public var notifyOnMcpWidgetChanges: Bool {
        didSet { userDefaults.set(notifyOnMcpWidgetChanges, forKey: Self.notifyMcpWidgetKey) }
    }

    public var slackNotificationPreview: Bool {
        didSet { userDefaults.set(slackNotificationPreview, forKey: Self.slackNotificationPreviewKey) }
    }

    public var aiResolveEnabled: Bool {
        didSet { userDefaults.set(aiResolveEnabled, forKey: Self.aiResolveEnabledKey) }
    }

    public var protectedBranches: [String] {
        didSet { userDefaults.set(protectedBranches, forKey: Self.protectedBranchesKey) }
    }

    public var calendarRemindersEnabled: Bool {
        didSet { userDefaults.set(calendarRemindersEnabled, forKey: Self.calendarRemindersEnabledKey) }
    }

    public var calendarLeadMinutes: Int {
        didSet { userDefaults.set(calendarLeadMinutes, forKey: Self.calendarLeadMinutesKey) }
    }

    public var calendarTimeSensitive: Bool {
        didSet { userDefaults.set(calendarTimeSensitive, forKey: Self.calendarTimeSensitiveKey) }
    }

    public var excludedCalendarIds: Set<String> {
        didSet { userDefaults.set(excludedCalendarIds.sorted(), forKey: Self.excludedCalendarIdsKey) }
    }

    public var tmetricMcpServerId: UUID? {
        didSet { userDefaults.set(tmetricMcpServerId?.uuidString, forKey: Self.tmetricServerKey) }
    }

    public var linearTeamRepositories: [String: String] {
        didSet { userDefaults.set(try? JSONEncoder().encode(linearTeamRepositories), forKey: Self.linearTeamRepositoriesKey) }
    }

    public var startTaskUsesWorktree: Bool {
        didSet { userDefaults.set(startTaskUsesWorktree, forKey: Self.startTaskUsesWorktreeKey) }
    }

    public var startTaskLabel: String {
        didSet { userDefaults.set(startTaskLabel, forKey: Self.startTaskLabelKey) }
    }

    public var startTaskOpensHerdrTab: Bool {
        didSet { userDefaults.set(startTaskOpensHerdrTab, forKey: Self.startTaskOpensHerdrTabKey) }
    }

    public var startTaskLinearStateName: String {
        didSet { userDefaults.set(startTaskLinearStateName, forKey: Self.startTaskLinearStateNameKey) }
    }

    public var dismissedTaskSourceHints: Set<String> {
        didSet { userDefaults.set(dismissedTaskSourceHints.sorted(), forKey: Self.dismissedTaskSourceHintsKey) }
    }

    public internal(set) var modelIds: [ModelRole: String]

    public init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
        connector = ConnectorSettings(userDefaults: userDefaults)
        insights = InsightsSettings(userDefaults: userDefaults)
        tasks = TaskSettings(userDefaults: userDefaults)
        focusReply = FocusReplySettings(userDefaults: userDefaults)
        alerts = SectionAlertSettings(userDefaults: userDefaults)
        ignoredProjects = IgnoredProjectSettings(userDefaults: userDefaults)
        preferences = AppPreferences(userDefaults: userDefaults)
        Self.migrate(userDefaults)
        Self.migrateModelKeys(in: userDefaults)
        projectsFolderPath = userDefaults.string(forKey: Self.projectsFolderKey) ?? Self.defaultProjectsFolderPath
        gitlabBaseUrl = userDefaults.string(forKey: Self.gitlabBaseUrlKey) ?? Self.defaultGitlabBaseUrl
        githubBaseUrl = userDefaults.string(forKey: Self.githubBaseUrlKey) ?? Self.defaultGithubBaseUrl
        showDockIcon = userDefaults.bool(forKey: Self.showDockIconKey)
        notifyWhenAgentNeedsMe = userDefaults.object(forKey: Self.notifyAgentKey) as? Bool ?? true
        notifyWhenTaskAssigned = userDefaults.object(forKey: Self.notifyTaskKey) as? Bool ?? true
        voiceEnabled = userDefaults.bool(forKey: Self.voiceEnabledKey)
        pushToTalkKey = userDefaults.string(forKey: Self.pushToTalkKeyKey).flatMap(PushToTalkKey.init(rawValue:)) ?? .rightOption
        voiceReleaseAction =
            userDefaults.string(forKey: Self.voiceReleaseActionKey).flatMap(VoiceReleaseAction.init(rawValue:)) ?? .runCommands
        speaksAlerts = userDefaults.bool(forKey: Self.speaksAlertsKey)
        quietHoursEnabled = userDefaults.bool(forKey: Self.quietHoursEnabledKey)
        quietHoursStartMinute = QuietHours.clamped(
            userDefaults.object(forKey: Self.quietHoursStartKey) as? Int ?? QuietHours.defaultStartMinute)
        quietHoursEndMinute = QuietHours.clamped(userDefaults.object(forKey: Self.quietHoursEndKey) as? Int ?? QuietHours.defaultEndMinute)
        mutedUntil = userDefaults.object(forKey: Self.mutedUntilKey) as? Date
        notifyOnSlack = userDefaults.object(forKey: Self.notifySlackKey) as? Bool ?? true
        focusAutoReplyEnabled = userDefaults.bool(forKey: Self.focusAutoReplyKey)
        focusIncludesTaskName = userDefaults.object(forKey: Self.focusIncludesTaskNameKey) as? Bool ?? false
        focusSpeaksReminders = userDefaults.object(forKey: Self.focusSpeaksRemindersKey) as? Bool ?? true
        notifyOnMcpWidgetChanges = userDefaults.object(forKey: Self.notifyMcpWidgetKey) as? Bool ?? true
        slackNotificationPreview = userDefaults.bool(forKey: Self.slackNotificationPreviewKey)
        aiResolveEnabled = userDefaults.object(forKey: Self.aiResolveEnabledKey) as? Bool ?? false
        protectedBranches = userDefaults.stringArray(forKey: Self.protectedBranchesKey) ?? GitPushPolicy.defaultProtectedBranches
        calendarRemindersEnabled = userDefaults.bool(forKey: Self.calendarRemindersEnabledKey)
        let storedLeadMinutes = userDefaults.integer(forKey: Self.calendarLeadMinutesKey)
        calendarLeadMinutes = Self.calendarLeadMinuteOptions.contains(storedLeadMinutes) ? storedLeadMinutes : Self.defaultCalendarLeadMinutes
        calendarTimeSensitive = userDefaults.bool(forKey: Self.calendarTimeSensitiveKey)
        excludedCalendarIds = Set(userDefaults.stringArray(forKey: Self.excludedCalendarIdsKey) ?? [])
        tmetricMcpServerId = userDefaults.string(forKey: Self.tmetricServerKey).flatMap(UUID.init(uuidString:))
        linearTeamRepositories =
            userDefaults.data(forKey: Self.linearTeamRepositoriesKey).flatMap { try? JSONDecoder().decode([String: String].self, from: $0) } ?? [:]
        startTaskUsesWorktree = userDefaults.bool(forKey: Self.startTaskUsesWorktreeKey)
        startTaskLabel = userDefaults.string(forKey: Self.startTaskLabelKey) ?? ""
        startTaskOpensHerdrTab = userDefaults.bool(forKey: Self.startTaskOpensHerdrTabKey)
        startTaskLinearStateName = userDefaults.string(forKey: Self.startTaskLinearStateNameKey) ?? ""
        dismissedTaskSourceHints = Set(userDefaults.stringArray(forKey: Self.dismissedTaskSourceHintsKey) ?? [])
        modelIds = Self.loadModelIds(from: userDefaults)
    }
}
