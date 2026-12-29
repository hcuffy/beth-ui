import BethCore
import SwiftUI

struct ProjectRowView: View {
    let repository: GitRepository
    let ignoredProjects: IgnoredProjectSettings
    var parentLabel: String?
    let review: ApprovalReview
    @Environment(GitActionsStore.self) private var gitActions
    @State private var isHovering = false
    @FocusState private var isIgnoreButtonFocused: Bool

    var body: some View {
        HStack(spacing: 8) {
            summary
                .opacity(isIgnored ? 0.5 : 1)
            if isIgnored {
                Text("Ignored")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            ignoreButton
        }
        .padding(.vertical, 2)
        .onHover { isHovering = $0 }
        .contextMenu {
            if repository.errorMessage == nil {
                GitActionMenuItems(repository: repository, store: gitActions, style: .menu)
                Divider()
            }
            Button(ignoreTitle, systemImage: ignoreSymbol) { ignoredProjects.toggle(repository.path) }
        }
    }

    private var isIgnored: Bool { ignoredProjects.isIgnored(repository.path) }
    private var ignoreTitle: String { isIgnored ? "Restore project" : "Ignore project" }
    private var ignoreSymbol: String { isIgnored ? "eye" : "eye.slash" }

    private var ignoreButton: some View {
        Button {
            ignoredProjects.toggle(repository.path)
        } label: {
            Image(systemName: ignoreSymbol)
                .frame(width: 20, height: 20)
                .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .foregroundStyle(.secondary)
        .focused($isIgnoreButtonFocused)
        .opacity(isHovering || isIgnoreButtonFocused ? 1 : 0)
        .tooltip(isIgnored ? "Count this project again" : "Ignore: leave this project out of the sidebar count")
        .accessibilityLabel("\(ignoreTitle) \(repository.name)")
    }

    private var summary: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(repository.name)
                    .font(.headline)
                    .lineLimit(1)
                if let parentLabel {
                    Text(parentLabel)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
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
                    ApprovalBadgeView(repositoryName: repository.name, review: review)
                }
            }
            Spacer(minLength: 4)
            if let aheadBehind = repository.aheadBehind {
                AheadBehindView(aheadBehind: aheadBehind)
            }
            if repository.isDirty {
                ChangedFilesBadge(text: "\(repository.changedFileCount)", count: repository.changedFileCount)
                    .font(.caption.monospacedDigit().weight(.semibold))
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
                    .accessibilityLabel(CountPhrase.commitsAhead(aheadBehind.ahead))
            }
            if aheadBehind.behind > 0 {
                Label("\(aheadBehind.behind)", systemImage: "arrow.down")
                    .accessibilityLabel(CountPhrase.commitsBehind(aheadBehind.behind))
            }
        }
        .labelStyle(.titleAndIcon)
        .font(.caption.monospacedDigit())
        .foregroundStyle(.secondary)
    }
}
