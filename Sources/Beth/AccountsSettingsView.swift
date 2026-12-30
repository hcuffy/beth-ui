import BethCore
import SwiftUI

struct AccountsSettingsView: View {
    let settings: AppSettings
    let secretStore: any SecretStore
    let customAccountsStore: CustomAccountsStore
    let tmetricStore: TMetricStore
    let discoveryStore: McpDiscoveryStore
    let tokenRefresher: TokenRefresher

    var body: some View {
        Form {
            ForEach(Integration.allCases) { integration in
                Section {
                    if integration == .tmetric {
                        TMetricAccountRow(store: tmetricStore, customAccountsStore: customAccountsStore, discoveryStore: discoveryStore)
                    } else {
                        AccountRowView(
                            integration: integration, secretStore: secretStore, check: tokenRefresher.status(for: integration))
                    }
                    if integration == .gitlab {
                        BaseUrlField(title: "Base URL", source: .gitlab, settings: settings, tokenRefresher: tokenRefresher)
                    }
                    if integration == .github {
                        BaseUrlField(
                            title: "Base URL (GitHub Enterprise: your server)", source: .github, settings: settings, tokenRefresher: tokenRefresher)
                    }
                }
            }
            CustomAccountsSection(store: customAccountsStore, discoveryStore: discoveryStore, tmetricStore: tmetricStore)
        }
        .formStyle(.grouped)
    }
}
