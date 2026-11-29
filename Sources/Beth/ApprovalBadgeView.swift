import SwiftUI

struct ApprovalBadgeView: View {
    let onApprove: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Label("Filters defined in this repo's git config — approve to scan", systemImage: "exclamationmark.shield.fill")
                .font(.caption)
                .foregroundStyle(.orange)
                .lineLimit(2)
            Button("Approve", action: onApprove)
                .controlSize(.small)
        }
    }
}
