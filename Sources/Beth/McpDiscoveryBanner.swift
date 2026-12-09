import BethCore
import SwiftUI

struct McpDiscoveryBanner: View {
    let store: McpDiscoveryStore
    let tmetricStore: TMetricStore
    @State private var isShowingSheet = false

    var body: some View {
        banner
            .sheet(isPresented: $isShowingSheet) {
                McpDiscoverySheet(store: store, tmetricStore: tmetricStore, focus: nil) { isShowingSheet = false }
            }
    }

    @ViewBuilder
    private var banner: some View {
        if store.isOfferingScan {
            OfferBanner(
                symbol: "puzzlepiece.extension",
                message: "Beth can look for MCP servers you already set up in other tools. Look now?",
                primary: OfferBannerAction(
                    "Look",
                    tooltip: "Reads your Claude Code, Cursor and Claude Desktop configs and project .mcp.json files"
                ) { Task { await store.acceptScanOffer() } },
                secondary: OfferBannerAction("Not now", tooltip: "You can look later with Discover in Settings, Accounts") {
                    store.declineScanOffer()
                }
            )
        } else if store.bannerCount > 0 {
            OfferBanner(
                symbol: "puzzlepiece.extension",
                message: foundMessage,
                primary: OfferBannerAction("Review and import", tooltip: "Choose which servers to add to Beth") { isShowingSheet = true },
                secondary: OfferBannerAction("Dismiss", tooltip: "Hide this notice") { store.dismissBanner() }
            )
        }
    }

    private var foundMessage: String {
        let plural = store.bannerCount == 1 ? "" : "s"
        return "Found \(store.bannerCount) MCP server\(plural) in your Claude Code, Cursor and Claude Desktop configs."
    }
}
