import BethCore
import SwiftUI

struct FeatureFaultBanner: View {
    let feature: FeatureId
    let actions: FaultActions
    @Environment(FeatureSupervisor.self) private var supervisor

    var body: some View {
        if let report = supervisor.faultReport(for: feature) {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.octagon.fill").foregroundStyle(.red)
                Text(verbatim: report.bannerText)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button("Retry") { Task { await actions.retry() } }
                    .tooltip("Try \(feature.title) again now")
                CopyFaultReportButton(report: report)
                Button("Open settings") { actions.openSettings() }
                    .tooltip("Open the \(feature.title) settings")
            }
            .font(.callout)
            .controlSize(.small)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(.red.opacity(0.1))
            .accessibilityElement(children: .contain)
        }
    }
}
