import BethCore

@MainActor
struct ServiceFaults {
    static let features: [FeatureId] = [.helper, .connector, .mcpServers]

    let supervisor: FeatureSupervisor
    let appModel: AppModel
    let openMainWindow: () -> Void

    var faultedFeatures: [FeatureId] {
        Self.features.filter { supervisor.health(of: $0).isFaulted }
    }

    func actions(for feature: FeatureId) -> FaultActions {
        FaultActions(
            retry: { [supervisor] in await supervisor.resume(feature) },
            openSettings: { [appModel, openMainWindow] in
                appModel.settingsTab = Self.settingsTab(for: feature)
                appModel.selection = .settings
                openMainWindow()
                ActivationPolicy.bringToFront()
            })
    }

    private static func settingsTab(for feature: FeatureId) -> SettingsTab {
        switch feature {
        case .connector: .remoteConnector
        case .mcpServers: .accounts
        default: .general
        }
    }
}
