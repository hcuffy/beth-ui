import BethCore
import SwiftUI

extension BackgroundChecksGate {
    static let shared = BackgroundChecksGate()
}

struct BackgroundChecksBanner: View {
    let gate: BackgroundChecksGate
    let appModel: AppModel

    var body: some View {
        if gate.isPaused {
            OfferBanner(
                symbol: "pause.circle",
                message: "Background checks are paused because Beth did not close properly. "
                    + "Slack, Focus auto-reply, Tasks, TMetric, MCP widgets and updates wait until you resume them.",
                primary: OfferBannerAction("Resume Checks", tooltip: "Starts the paused checks now.") { gate.resume() },
                secondary: OfferBannerAction("Open Settings", tooltip: "Change settings before the checks start.") {
                    appModel.selection = .settings
                })
        }
    }
}
