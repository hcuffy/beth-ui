import BethCore
import SwiftUI

struct InsightRowView: View {
    let row: InsightRowModel
    let sendToClaude: () -> Void
    let markDone: () -> Void
    let dismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: row.title)
                    .font(.headline)
                Spacer()
                if let badge = row.scenarioBadge {
                    Label(badge, systemImage: "point.3.connected.trianglepath.dotted")
                        .font(.caption)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(.tint.opacity(0.18), in: .capsule)
                }
                Text(verbatim: row.kindTitle)
                    .font(.caption)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(.quaternary, in: .capsule)
            }
            Text(verbatim: row.evidenceLine)
                .font(.callout)
            if let estimate = row.estimateLine {
                Text(verbatim: estimate)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            if let related = row.relatedLine {
                Text(verbatim: related)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            if let status = row.statusLine {
                Label(status, systemImage: "checkmark.circle")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            ForEach(row.examples, id: \.self) { example in
                Text(verbatim: "- \(example)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            actions
        }
        .padding(.vertical, 6)
    }

    private var actions: some View {
        HStack {
            Button("Send to Claude", action: sendToClaude)
                .disabled(!row.canSend)
                .tooltip(row.canSend ? "Review the prompt, then open Claude in a new terminal tab" : "The prompt looks like it contains a secret")
            Button("Done", action: markDone)
                .disabled(!row.canMarkDone)
            Button("Dismiss", role: .destructive, action: dismiss)
        }
        .padding(.top, 2)
    }
}
