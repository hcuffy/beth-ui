import BethCore
import SwiftUI

struct MainWindowBanners: View {
    let commandInstall: BethCommandInstallModel
    let discoveryStore: McpDiscoveryStore
    let tmetricStore: TMetricStore
    let focusCoordinator: FocusCoordinator
    let appModel: AppModel

    var body: some View {
        VStack(spacing: 0) {
            BethCommandInstallBanner(model: commandInstall)
            McpDiscoveryBanner(store: discoveryStore, tmetricStore: tmetricStore)
            FocusPendingBanner(coordinator: focusCoordinator, appModel: appModel)
        }
    }
}
