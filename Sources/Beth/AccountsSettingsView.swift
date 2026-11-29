import BethCore
import SwiftUI

struct AccountsSettingsView: View {
    @Bindable var settings: AppSettings
    let secretStore: any SecretStore
    let customAccountsStore: CustomAccountsStore
    let tmetricStore: TMetricStore
    let discoveryStore: McpDiscoveryStore
    let projectsStore: ProjectsStore

    var body: some View {
        Form {
            ForEach(Integration.allCases) { integration in
                Section {
                    if integration == .tmetric {
                        TMetricAccountRow(store: tmetricStore, customAccountsStore: customAccountsStore, discoveryStore: discoveryStore)
                    } else {
                        AccountRowView(integration: integration, secretStore: secretStore)
                    }
                    if integration == .gitlab {
                        TextField("Base URL", text: $settings.gitlabBaseUrl)
                            .textFieldStyle(.roundedBorder)
                    }
                    if integration == .github {
                        TextField("Base URL (GitHub Enterprise: your server)", text: $settings.githubBaseUrl)
                            .textFieldStyle(.roundedBorder)
                    }
                }
            }
            StartTaskSettingsSection(settings: settings, projectsStore: projectsStore)
            CustomAccountsSection(store: customAccountsStore, discoveryStore: discoveryStore, tmetricStore: tmetricStore)
        }
        .formStyle(.grouped)
    }
}
