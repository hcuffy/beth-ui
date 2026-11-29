import BethCore
import SwiftUI

struct McpDiscoveryBanner: View {
    let store: McpDiscoveryStore
    let tmetricStore: TMetricStore
    @State private var isShowingSheet = false

    var body: some View {
        VStack(spacing: 0) {
            banner
        }
        .sheet(isPresented: $isShowingSheet) {
            McpDiscoverySheet(store: store, tmetricStore: tmetricStore, focus: nil) { isShowingSheet = false }
        }
    }

    @ViewBuilder
    private var banner: some View {
        if store.bannerCount > 0 {
            HStack {
                Image(systemName: "puzzlepiece.extension")
                Text(
                    "Found \(store.bannerCount) MCP server\(store.bannerCount == 1 ? "" : "s") in your Claude Code, Cursor and Claude Desktop configs."
                )
                Button("Review and import") { isShowingSheet = true }
                Spacer()
                Button("Dismiss", systemImage: "xmark") { store.dismissBanner() }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
            }
            .padding(10)
            .background(.quaternary)
        }
    }
}
