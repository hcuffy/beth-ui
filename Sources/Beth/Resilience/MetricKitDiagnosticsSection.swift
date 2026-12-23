import BethCore
import SwiftUI

struct MetricKitDiagnosticsSection: View {
    private static let shownLimit = 10

    @State private var summaries: [MetricKitDiagnosticSummary]?

    var body: some View {
        Section("System diagnostics") {
            if let summaries {
                if summaries.isEmpty {
                    Text("macOS has not reported any hangs or crashes.").foregroundStyle(.secondary)
                }
                ForEach(summaries.suffix(Self.shownLimit).reversed()) { summary in
                    VStack(alignment: .leading) {
                        Text(summary.begin.formatted(date: .abbreviated, time: .shortened))
                        Text(summary.detail).font(.caption).foregroundStyle(.secondary)
                    }
                }
                if !summaries.isEmpty {
                    Button("Clear system diagnostics") { clear() }
                }
            } else {
                ProgressView()
            }
        }
        .task { summaries = await MetricKitDiagnosticRecorder.shared.summaries() }
    }

    private func clear() {
        summaries = []
        Task { await MetricKitDiagnosticRecorder.shared.clear() }
    }
}
