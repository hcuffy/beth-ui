import BethCore
import SwiftUI

struct AgentRowView: View {
    let snapshot: SessionSnapshot
    var hit: SessionSearchHit?

    var body: some View {
        HStack(spacing: 10) {
            AgentStatusIcon(status: snapshot.status)
                .frame(width: 18)
            VStack(alignment: .leading, spacing: 2) {
                Text(snapshot.title)
                    .font(.headline)
                    .lineLimit(1)
                Text(detailLine)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                if let snippet = hit?.snippet {
                    Text(HighlightedText.attributed(snippet.text, ranges: snippet.highlights))
                        .font(.caption)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 2) {
                if hit != nil {
                    Text(hit?.location == .title ? "Title" : "Conversation")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Text(snapshot.configLabel)
                    .font(.caption2)
                    .padding(.horizontal, 6)
                    .background(.quaternary, in: .capsule)
                Text(snapshot.modified, format: .relative(presentation: .named))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    private var detailLine: String {
        [snapshot.projectName, snapshot.branch].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}
