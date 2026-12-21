import BethCore
import Foundation

@MainActor
enum UpdateStatusText {
    static func versionLine(source: UpdateSource) -> String {
        let version = source.currentVersion.map(String.init(describing:)) ?? "development build"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String
        return build.map { "\(version) (build \($0))" } ?? version
    }

    static func status(for store: UpdateStore) -> String {
        if let reason = store.source.unavailableReason { return reason }
        switch store.state {
        case .idle: return lastChecked(store.settings.lastCheckDate) + notInstallableNote(store.source)
        case .checking: return "Checking for updates…"
        case .upToDate: return "Beth is up to date. " + lastChecked(store.settings.lastCheckDate)
        case .available(let release): return "Beth \(release.version) is available." + notInstallableNote(store.source, release: release)
        case .downloading(let release, let progress): return "Downloading Beth \(release.version), \(Int(progress * 100)) percent."
        case .ready(let release):
            return "Beth \(release.version) is ready." + (store.settings.installsAutomatically ? " It installs when you quit Beth." : "")
        case .installing(let release): return "Installing Beth \(release.version)…"
        case .failed(let message, _): return message
        }
    }

    private static func lastChecked(_ date: Date?) -> String {
        guard let date else { return "Not checked yet." }
        return "Last checked " + date.formatted(.relative(presentation: .named)) + "."
    }

    private static func notInstallableNote(_ source: UpdateSource, release: UpdateRelease? = nil) -> String {
        guard !source.canInstall || release?.isInstallable == false else { return "" }
        return " This build opens the release page instead of installing."
    }
}
