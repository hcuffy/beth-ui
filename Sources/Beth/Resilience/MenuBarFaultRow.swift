import BethCore
import SwiftUI

struct MenuBarFaultRow: View {
    let report: ErrorReport
    let actions: FaultActions

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label {
                Text(verbatim: report.bannerText).lineLimit(2)
            } icon: {
                Image(systemName: "exclamationmark.octagon.fill").foregroundStyle(.red)
            }
            .font(.callout)
            HStack(spacing: 8) {
                Button("Retry") { Task { await actions.retry() } }
                    .tooltip("Try \(report.feature.title) again now")
                CopyFaultReportButton(report: report)
                Button("Open settings") { actions.openSettings() }
                    .tooltip("Check the \(report.feature.title) account in Settings")
            }
            .buttonStyle(.link)
            .controlSize(.small)
        }
        .accessibilityElement(children: .contain)
    }
}
