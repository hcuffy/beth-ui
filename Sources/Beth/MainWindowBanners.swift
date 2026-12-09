import BethCore
import SwiftUI

struct MainWindowBanners: View {
    let commandInstall: BethCommandInstallModel
    let discoveryStore: McpDiscoveryStore
    let tmetricStore: TMetricStore

    var body: some View {
        VStack(spacing: 0) {
            BethCommandInstallBanner(model: commandInstall)
            McpDiscoveryBanner(store: discoveryStore, tmetricStore: tmetricStore)
        }
    }
}
