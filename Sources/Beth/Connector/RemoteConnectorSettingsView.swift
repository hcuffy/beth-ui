import BethCore
import SwiftUI

struct RemoteConnectorSettingsView: View {
    let host: ConnectorHost
    @State private var portText: String
    @State private var notificationsAllowed = true
    @FocusState private var isPortFocused: Bool

    init(host: ConnectorHost) {
        self.host = host
        _portText = State(initialValue: String(host.settings.port))
    }

    var body: some View {
        @Bindable var settings = host.settings
        Form {
            Section {
                Toggle(
                    "Run the remote connector",
                    isOn: Binding(
                        get: { settings.isEnabled },
                        set: { newValue in
                            settings.isEnabled = newValue
                            _ = storePort()
                            host.apply()
                        }))
                Text(host.status.text)
                    .font(.callout)
                    .foregroundStyle(isFailed ? .red : .secondary)
                if !notificationsAllowed {
                    Text(
                        "Notifications are not allowed for Beth, so write tools cannot ask you for approval and will fail. Allow them in System Settings."
                    )
                    .font(.callout)
                    .foregroundStyle(.red)
                }
                portField
                publicUrlField(settings: settings)
            } footer: {
                Text(
                    "Beth listens on 127.0.0.1 only. You run your own tunnel (Cloudflare Tunnel, ngrok, Tailscale Funnel) and paste its public URL here."
                )
            }
            Section("Access token") { RemoteConnectorTokenRow(host: host) }
            Section("Connector setup") { RemoteConnectorSetupSection(host: host) }
            Section("Tools") { RemoteConnectorToolsSection(settings: settings) }
            Section("Call log") { RemoteConnectorLogSection(log: host.log) }
        }
        .formStyle(.grouped)
        .task { notificationsAllowed = await NotificationService.shared.isAuthorized() }
    }

    private var isFailed: Bool {
        if case .failed = host.status { true } else { false }
    }

    private var portField: some View {
        VStack(alignment: .leading, spacing: 4) {
            TextField("Port", text: $portText)
                .focused($isPortFocused)
                .onSubmit(applyPort)
                .onChange(of: isPortFocused) { _, isFocused in
                    if !isFocused { applyPort() }
                }
                .onDisappear { applyPort() }
            if let message = ConnectorSettings.portMessage(portText) {
                Text(message).font(.caption).foregroundStyle(.red)
            }
        }
    }

    private func publicUrlField(settings: ConnectorSettings) -> some View {
        @Bindable var settings = settings
        return VStack(alignment: .leading, spacing: 4) {
            TextField("Public URL", text: $settings.publicUrl, prompt: Text("https://beth.example.com"))
                .autocorrectionDisabled()
            if let message = ConnectorEndpoint.message(for: settings.publicUrl) {
                Text(message).font(.caption).foregroundStyle(.red)
            } else if let endpoint = ConnectorEndpoint.endpoint(for: settings.publicUrl) {
                Text("Endpoint: \(endpoint)").font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
            }
        }
    }

    private func applyPort() {
        if storePort() { host.apply() }
    }

    private func storePort() -> Bool {
        guard ConnectorSettings.portMessage(portText) == nil, let value = Int(portText.trimmingCharacters(in: .whitespaces)) else { return false }
        guard value != host.settings.port else { return false }
        host.settings.port = value
        return true
    }
}
