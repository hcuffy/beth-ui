import BethCore
import SwiftUI

struct MainWindowBanners: View {
    let commandInstall: BethCommandInstallModel
    let discoveryStore: McpDiscoveryStore
    let tmetricStore: TMetricStore
    let focusCoordinator: FocusCoordinator
    let appModel: AppModel
    let updateStore: UpdateStore

    var body: some View {
        VStack(spacing: 0) {
            SafeModeBanner()
            ServiceFaultBanners(appModel: appModel)
            UpdateBanner(store: updateStore)
            BethCommandInstallBanner(model: commandInstall)
            McpDiscoveryBanner(store: discoveryStore, tmetricStore: tmetricStore)
            VacationActiveBanner(coordinator: focusCoordinator.vacation)
            FocusPendingBanner(coordinator: focusCoordinator)
        }
    }
}
