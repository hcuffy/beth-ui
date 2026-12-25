import Foundation

public enum VoiceSection: String, CaseIterable, Sendable {
    case agents, inbox, projects, tasks, calendar, slack, time, mcp, plugins, insights, settings
}

public enum VoiceSettingsTab: String, CaseIterable, Sendable {
    case general, accounts, tasks, workspace, agents, models, notifications, calendar, voice, insights, remoteConnector, diagnostics
}

public enum VoiceScreenTask: CaseIterable, Sendable {
    case approveRepository
    case manageTokens
    case uninstall
    case deleteInsightsData
    case resetGit
    case dropStash

    public var section: VoiceSection {
        switch self {
        case .approveRepository, .resetGit, .dropStash: .projects
        case .manageTokens, .uninstall, .deleteInsightsData: .settings
        }
    }

    public var settingsTab: VoiceSettingsTab? {
        switch self {
        case .manageTokens: .accounts
        case .uninstall: .general
        case .deleteInsightsData: .insights
        case .approveRepository, .resetGit, .dropStash: nil
        }
    }
}

public enum VoiceActionRisk: Sendable {
    case immediate
    case undoable
    case confirm
    case screenOnly
}

public enum VoiceAction: Equatable, Sendable {
    case navigate(VoiceSection)
    case openSettings(VoiceSettingsTab)
    case setTerminal(isVisible: Bool)
    case setFocus(Bool)
    case setVacation(Bool)
    case screenTask(VoiceScreenTask)
    case confirm
    case cancel
    case undo
    case stopListening

    public var risk: VoiceActionRisk {
        switch self {
        case .navigate, .openSettings, .confirm, .cancel, .undo, .stopListening: .immediate
        case .setTerminal: .undoable
        case .setFocus, .setVacation: .confirm
        case .screenTask: .screenOnly
        }
    }
}
