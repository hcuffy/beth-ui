import AppKit
import BethCore
import SwiftUI

struct AppChoicePickerRow: View {
    let title: String
    let candidates: [KnownApp]
    let noneFoundText: String
    @Binding var choice: AppChoice

    @State private var installedApps: [KnownApp] = []

    var body: some View {
        LabeledContent(title) {
            HStack {
                Picker(title, selection: $choice) {
                    Text(automaticTitle).tag(AppChoice.auto)
                    ForEach(installedApps, id: \.bundleIdentifier) { app in
                        Text(app.name).tag(AppChoice.known(app.bundleIdentifier))
                    }
                    if let missingTitle {
                        Text(missingTitle).tag(choice)
                    }
                    if case .custom(let path) = choice {
                        Text(AppResolver.displayName(forPath: path)).tag(choice)
                    }
                }
                .labelsHidden()
                Button("Choose app…", action: chooseApp)
                    .tooltip("Pick any application from your Mac.")
            }
        }
        .task { installedApps = findInstalledApps() }
    }

    private func findInstalledApps() -> [KnownApp] {
        let provider = WorkspaceInstalledApps()
        return candidates.filter { provider.applicationURL(bundleIdentifier: $0.bundleIdentifier) != nil }
    }

    private var missingTitle: String? {
        guard case .known(let bundleIdentifier) = choice, !installedApps.contains(where: { $0.bundleIdentifier == bundleIdentifier }) else {
            return nil
        }
        let name = candidates.first { $0.bundleIdentifier == bundleIdentifier }?.name ?? bundleIdentifier
        return "\(name) (not installed)"
    }

    private var automaticTitle: String {
        guard let first = installedApps.first else { return noneFoundText }
        return "Automatic (\(first.name))"
    }

    private func chooseApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.prompt = "Choose"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        choice = .custom(url.path)
    }
}
