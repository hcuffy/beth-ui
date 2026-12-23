import BethCore
import SwiftUI

struct DiagnosticsSettingsView: View {
    @Environment(FeatureSupervisor.self) private var supervisor
    @State private var reports: [CrashReport]?
    @State private var shownReport: CrashReport?

    var body: some View {
        Form {
            Section("Feature health") {
                ForEach(supervisor.visibleFeatures, id: \.self) { feature in
                    FeatureHealthRow(feature: feature, health: supervisor.health(of: feature))
                }
            }
            Section("Crash reports") {
                if let reports {
                    if reports.isEmpty {
                        Text("No recent crash reports.").foregroundStyle(.secondary)
                    }
                    ForEach(reports) { report in
                        row(report)
                    }
                } else {
                    ProgressView()
                }
            }
            MetricKitDiagnosticsSection()
        }
        .formStyle(.grouped)
        .task { reports = await Self.recentReports() }
        .sheet(item: $shownReport) { CrashReportSheet(report: $0) }
    }

    private func row(_ report: CrashReport) -> some View {
        HStack {
            VStack(alignment: .leading) {
                Text(report.summary.timestamp.formatted(date: .abbreviated, time: .shortened))
                Text("\(report.summary.attributedFeature?.title ?? "Unknown feature"), \(report.summary.exceptionType)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            CopyCrashReportButton(summary: report.summary)
            Button("Show") { shownReport = report }
        }
    }

    @concurrent
    private static func recentReports() async -> [CrashReport] {
        CrashReportReader().reports(since: CrashReportReader.defaultCutoff())
    }
}
