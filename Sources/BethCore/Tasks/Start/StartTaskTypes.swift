import Foundation

public enum StartTaskStep: String, CaseIterable, Sendable, Equatable {
    case createBranch
    case startTimer
    case markStarted
    case openClaude

    public var title: String {
        switch self {
        case .createBranch: "Create branch"
        case .startTimer: "Start timer"
        case .markStarted: "Mark as started"
        case .openClaude: "Open Claude"
        }
    }
}

public struct StartTaskStepPlan: Sendable, Equatable, Identifiable {
    public var step: StartTaskStep
    public var isEnabled: Bool

    public var id: StartTaskStep { step }

    public init(step: StartTaskStep, isEnabled: Bool) {
        self.step = step
        self.isEnabled = isEnabled
    }
}

public enum StartTaskBlocker: Sendable, Equatable {
    case noRepository
    case repositoryUnavailable(String)
    case dirtyWorkingTree
    case invalidBranchName(String)
    case branchExists(String)
    case worktreePathExists(String)

    public var message: String {
        switch self {
        case .noRepository: "Choose a repository first."
        case .repositoryUnavailable(let reason): reason
        case .dirtyWorkingTree: "The working tree has uncommitted changes. Commit or stash them, or use a worktree."
        case .invalidBranchName(let name): "\"\(name)\" is not a valid branch name."
        case .branchExists(let name): "The branch \"\(name)\" already exists."
        case .worktreePathExists(let path): "The folder \(path) already exists."
        }
    }
}

public struct StartTaskSettings: Sendable, Equatable {
    public var linearTeamRepositories: [String: String]
    public var usesWorktree: Bool
    public var label: String
    public var linearStateName: String
    public var opensHerdrTab: Bool
    public var sessionModelId: String?
    public var remoteConfiguration: RemoteSourceConfiguration
    public var hasTimer: Bool
    public var branchNameTemplate: String
    public var gitRemoteOverrides: [String: GitRemoteOverride]

    public init(
        linearTeamRepositories: [String: String] = [:], usesWorktree: Bool = false, label: String = "", linearStateName: String = "",
        opensHerdrTab: Bool = false,
        sessionModelId: String? = nil, remoteConfiguration: RemoteSourceConfiguration = RemoteSourceConfiguration(),
        hasTimer: Bool = false, branchNameTemplate: String = BranchNameTemplate.defaultValue,
        gitRemoteOverrides: [String: GitRemoteOverride] = [:]
    ) {
        self.linearTeamRepositories = linearTeamRepositories
        self.usesWorktree = usesWorktree
        self.label = label
        self.linearStateName = linearStateName
        self.opensHerdrTab = opensHerdrTab
        self.sessionModelId = sessionModelId
        self.remoteConfiguration = remoteConfiguration
        self.hasTimer = hasTimer
        self.branchNameTemplate = branchNameTemplate
        self.gitRemoteOverrides = gitRemoteOverrides
    }
}

extension AppSettings {
    public var startTaskSettings: StartTaskSettings {
        StartTaskSettings(
            linearTeamRepositories: linearTeamRepositories, usesWorktree: startTaskUsesWorktree, label: startTaskLabel,
            linearStateName: startTaskLinearStateName,
            opensHerdrTab: startTaskOpensHerdrTab,
            sessionModelId: modelId(for: .session),
            remoteConfiguration: RemoteSourceConfiguration(githubBaseUrl: githubBaseUrl, gitlabBaseUrl: gitlabBaseUrl),
            branchNameTemplate: preferences.git.effectiveBranchNameTemplate, gitRemoteOverrides: preferences.git.remoteOverrides)
    }
}

public struct StartTaskContext: Sendable {
    public var repositories: [GitRepository]
    public var origins: [String: RemoteRepository]
    public var settings: StartTaskSettings
    public var pathExists: @Sendable (String) -> Bool
    public var liveRefusals: [String: String] = [:]

    public init(
        repositories: [GitRepository], origins: [String: RemoteRepository], settings: StartTaskSettings,
        pathExists: @escaping @Sendable (String) -> Bool = { FileManager.default.fileExists(atPath: $0) }
    ) {
        self.repositories = repositories
        self.origins = origins
        self.settings = settings
        self.pathExists = pathExists
    }
}

public struct StartTaskLaunch: Sendable, Equatable {
    public var directory: String
    public var modelId: String?
    public var prompt: String

    public init(directory: String, modelId: String?, prompt: String) {
        self.directory = directory
        self.modelId = modelId
        self.prompt = prompt
    }
}
