import BethCore
import SwiftUI

struct UpdateBanner: View {
    let store: UpdateStore

    var body: some View {
        if let release = store.visibleRelease {
            content(for: release)
        }
    }

    @ViewBuilder
    private func content(for release: UpdateRelease) -> some View {
        switch store.state {
        case .downloading(_, let progress):
            progressRow("Downloading Beth \(release.version)…", progress: progress)
        case .installing:
            progressRow("Installing Beth \(release.version)…", progress: nil)
        case .ready:
            OfferBanner(
                symbol: "arrow.down.app", message: readyMessage(for: release),
                primary: OfferBannerAction("Restart Now", tooltip: "Installs the update and opens Beth again.") { install() },
                secondary: laterAction)
        case .failed(let message, _):
            OfferBanner(
                symbol: "exclamationmark.triangle", message: "Beth \(release.version) was not installed. \(message)",
                primary: OfferBannerAction("Try Again", tooltip: "Downloads and installs the update again.") { install() },
                secondary: laterAction)
        case .available, .idle, .checking, .upToDate:
            availableBanner(release)
        }
    }

    private func availableBanner(_ release: UpdateRelease) -> some View {
        let canInstall = store.source.canInstall && release.isInstallable
        let current = store.source.currentVersion.map(String.init(describing:)) ?? ""
        return OfferBanner(
            symbol: "arrow.down.app", message: "Beth \(release.version) is available. You have \(current).",
            primary: OfferBannerAction(
                canInstall ? "Update and Restart" : "View Release",
                tooltip: canInstall ? "Downloads, checks and installs the update, then opens Beth again." : "Opens the release page in your browser."
            ) {
                if canInstall { install() } else { NSWorkspace.shared.open(release.pageUrl) }
            },
            secondary: laterAction)
    }

    private func readyMessage(for release: UpdateRelease) -> String {
        let base = "Beth \(release.version) is ready."
        return store.settings.installsAutomatically ? base + " It installs when you quit Beth." : base
    }

    private var laterAction: OfferBannerAction {
        OfferBannerAction("Later", tooltip: "Hides this until you check again or open Beth again.") { store.dismissBanner() }
    }

    private func install() {
        guard AppRelaunch.confirmEndingPrograms() else { return }
        Task {
            if await store.updateNow() { AppRelaunch.perform() }
        }
    }

    private func progressRow(_ message: String, progress: Double?) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "arrow.down.app")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                Text(message)
                if let progress {
                    ProgressView(value: progress)
                        .frame(maxWidth: 200)
                } else {
                    ProgressView()
                        .controlSize(.small)
                }
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            Divider()
        }
    }
}
