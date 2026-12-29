import BethCore
import SwiftUI

struct ProjectDetailView: View {
    let repository: GitRepository
    let opener: TerminalOpener
    let modelId: String?
    let approval: ApprovalActions
    @Environment(GitActionsStore.self) private var gitActions

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                ProjectActionsView(repository: repository, opener: opener, modelId: modelId)
                if repository.trust == .needsApproval {
                    ApprovalBadgeView(repositoryName: repository.name, review: approval.review)
                }
                if repository.errorMessage == nil {
                    GitActionsView(repository: repository, store: gitActions, opener: opener)
                }
                if repository.trust == .approved {
                    Button("Revoke approval", systemImage: "xmark.shield", action: approval.revoke)
                        .controlSize(.small)
                }
                if let errorMessage = repository.errorMessage {
                    Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                } else {
                    ProjectBranchTable(branches: repository.branches)
                    ProjectWorktreeList(worktrees: repository.worktrees)
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationTitle(repository.name)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(repository.name)
                .font(.title2.weight(.semibold))
            Text(repository.path)
                .font(.callout.monospaced())
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
            if repository.errorMessage == nil {
                HStack(spacing: 12) {
                    Label(repository.currentBranch, systemImage: "arrow.triangle.branch")
                        .font(.callout.monospaced())
                    if repository.trust == .needsApproval {
                        Text("Status not scanned")
                            .foregroundStyle(.secondary)
                    } else {
                        if repository.isDirty {
                            ChangedFilesBadge(text: CountPhrase.changedFiles(repository.changedFileCount), count: repository.changedFileCount)
                        } else {
                            Text("Clean")
                                .foregroundStyle(.secondary)
                        }
                        if let aheadBehind = repository.aheadBehind {
                            AheadBehindView(aheadBehind: aheadBehind)
                        } else {
                            Text("No upstream")
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .font(.callout)
            }
        }
    }
}

struct ProjectBranchTable: View {
    let branches: [GitBranch]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Branches")
                .font(.headline)
            if branches.isEmpty {
                Text("No local branches.")
                    .foregroundStyle(.secondary)
            } else {
                Table(branches) {
                    TableColumn("Name") { branch in
                        HStack(spacing: 6) {
                            if branch.isCurrent {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(.tint)
                                    .accessibilityLabel("Current branch")
                            }
                            Text(branch.name)
                                .font(.body.monospaced())
                        }
                    }
                    TableColumn("Last commit") { branch in
                        if let date = branch.lastCommitDate {
                            Text(date, format: .relative(presentation: .named))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .width(min: 100, ideal: 140, max: 200)
                }
                .frame(height: min(CGFloat(branches.count) * 28 + 36, 320))
            }
        }
    }
}

struct ProjectWorktreeList: View {
    let worktrees: [GitWorktree]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Worktrees")
                .font(.headline)
            ForEach(worktrees) { worktree in
                HStack {
                    Text(worktree.path)
                        .font(.callout.monospaced())
                        .textSelection(.enabled)
                    Spacer()
                    Text(worktree.branch ?? "detached")
                        .font(.callout.monospaced())
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}
