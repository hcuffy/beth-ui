import BethCore
import SwiftUI

struct ProjectRowView: View {
    let repository: GitRepository
    let onApprove: () -> Void
    @Environment(GitActionsStore.self) private var gitActions

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(repository.name)
                    .font(.headline)
                    .lineLimit(1)
                if repository.errorMessage != nil {
                    Label("Could not read", systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                } else {
                    Label(repository.currentBranch, systemImage: repository.isDetached ? "pin" : "arrow.triangle.branch")
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                if repository.trust == .needsApproval {
                    ApprovalBadgeView(onApprove: onApprove)
                }
            }
            Spacer(minLength: 4)
            if let aheadBehind = repository.aheadBehind {
                AheadBehindView(aheadBehind: aheadBehind)
            }
            if repository.isDirty {
                Text("\(repository.changedFileCount)")
                    .font(.caption.monospacedDigit().weight(.semibold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background(Color.orange.opacity(0.2), in: .capsule)
                    .foregroundStyle(.orange)
                    .accessibilityLabel("\(repository.changedFileCount) changed files")
            }
        }
        .padding(.vertical, 2)
        .contextMenu {
            if repository.errorMessage == nil {
                GitActionMenuItems(repository: repository, store: gitActions, style: .menu)
            }
        }
    }
}

struct AheadBehindView: View {
    let aheadBehind: AheadBehind

    var body: some View {
        HStack(spacing: 4) {
            if aheadBehind.ahead > 0 {
                Label("\(aheadBehind.ahead)", systemImage: "arrow.up")
                    .accessibilityLabel("\(aheadBehind.ahead) commits ahead")
            }
            if aheadBehind.behind > 0 {
                Label("\(aheadBehind.behind)", systemImage: "arrow.down")
                    .accessibilityLabel("\(aheadBehind.behind) commits behind")
            }
        }
        .labelStyle(.titleAndIcon)
        .font(.caption.monospacedDigit())
        .foregroundStyle(.secondary)
    }
}
