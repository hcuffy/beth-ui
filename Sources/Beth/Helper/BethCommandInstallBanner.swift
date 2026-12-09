import SwiftUI

struct BethCommandInstallBanner: View {
    let model: BethCommandInstallModel

    var body: some View {
        if model.isOffering {
            OfferBanner(
                symbol: "terminal",
                message: "Add the `beth` command to your terminal?",
                primary: OfferBannerAction("Install", tooltip: "Shows what it will do first, then asks") { model.acceptOffer() },
                secondary: OfferBannerAction("Not now", tooltip: "You can install it later in Settings") { model.declineOffer() }
            )
        }
    }
}
