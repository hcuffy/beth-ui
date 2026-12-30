import BethCore
import SwiftUI

struct FeatureHealthRow: View {
    let feature: FeatureId
    let health: FeatureHealth
    let statusText: String
    @Environment(FeatureSupervisor.self) private var supervisor

    var body: some View {
        HStack {
            VStack(alignment: .leading) {
                Text(feature.title)
                Text(verbatim: ControlCharacterSanitizer.singleLine(statusText))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer()
            if let report = health.report {
                CopyFaultReportButton(report: report)
            }
            if health.canResume {
                Button("Resume") { Task { await supervisor.resume(feature) } }
                    .tooltip("Start \(feature.title) again now")
            }
        }
        .accessibilityElement(children: .contain)
    }
}
