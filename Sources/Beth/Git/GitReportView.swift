import BethCore
import SwiftUI

struct GitReportView: View {
    let path: String
    let store: GitActionsStore
    let opener: TerminalOpener

    var body: some View {
        if let report = store.report, report.path == path {
            VStack(alignment: .leading, spacing: 6) {
                switch report.outcome {
                case .succeeded(let message):
                    Label("\(report.title): \(firstLine(of: message))", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                case .refused(let message):
                    Label(message, systemImage: "lock.fill")
                        .foregroundStyle(.orange)
                case .failed(let failure):
                    Label("\(report.title) failed", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                    Text(failure.summary)
                    ScrollView {
                        Text(failure.message)
                            .font(.callout.monospaced())
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(8)
                    }
                    .frame(maxHeight: 140)
                    .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 6))
                    if failure.needsCredentials {
                        HStack {
                            Text("Run it in a Beth terminal to enter credentials")
                                .font(.callout)
                            Button("Open terminal here", systemImage: "terminal") { opener.open(in: path) }
                                .controlSize(.small)
                        }
                    }
                }
                Button("Dismiss") { store.clearReport() }
                    .controlSize(.small)
                    .buttonStyle(.link)
            }
            .font(.callout)
        }
    }

    private func firstLine(of message: String) -> String {
        message.split(whereSeparator: \.isNewline).last.map(String.init) ?? message
    }
}
