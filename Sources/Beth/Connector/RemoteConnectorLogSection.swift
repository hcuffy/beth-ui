import BethCore
import SwiftUI

struct RemoteConnectorLogSection: View {
    let log: ConnectorCallLog
    @State private var isConfirmingClear = false

    var body: some View {
        if log.entries.isEmpty {
            Text("No calls yet.").font(.callout).foregroundStyle(.secondary)
        } else {
            Table(Array(log.entries.reversed())) {
                TableColumn("Time") { entry in Text(entry.time.formatted(date: .abbreviated, time: .standard)) }
                TableColumn("Tool") { entry in Text(verbatim: entry.tool) }
                TableColumn("Outcome") { entry in Text(verbatim: entry.count.map { "\(entry.outcome.rawValue) ×\($0)" } ?? entry.outcome.rawValue) }
            }
            .frame(height: 180)
            Button("Clear log…") { isConfirmingClear = true }
                .confirmationDialog("Clear the call log?", isPresented: $isConfirmingClear) {
                    Button("Clear", role: .destructive) { log.clear() }
                }
        }
        Text(
            "The log keeps the time, the tool name and the outcome of the last \(ConnectorLimits.maximumLogEntries) calls. It never stores arguments, results or tokens."
        )
        .font(.caption)
        .foregroundStyle(.secondary)
    }
}
