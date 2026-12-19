import BethCore
import SwiftUI

struct InsightsHeaderView: View {
    let overview: InsightOverview
    let isScanning: Bool
    let scan: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(verbatim: overview.lastScanLine)
                    .font(.callout)
                Spacer()
                if isScanning { ProgressView().controlSize(.small) }
                Button("Scan now", action: scan)
                    .disabled(isScanning)
            }
            if let line = overview.skippedProtectedLine {
                Text(verbatim: line).font(.caption).foregroundStyle(.secondary)
            }
            if let line = overview.skippedRepositoriesLine {
                Text(verbatim: line).font(.caption).foregroundStyle(.secondary)
            }
            if let line = overview.unreadableLine {
                Text(verbatim: line).font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(12)
    }
}
