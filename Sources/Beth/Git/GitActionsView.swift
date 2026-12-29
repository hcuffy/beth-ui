import BethCore
import SwiftUI

struct GitActionsView: View {
    let repository: GitRepository
    let store: GitActionsStore
    let opener: TerminalOpener

    private var refusal: String? { GitActionService.refusal(for: repository) }
    private var isEnabled: Bool { refusal == nil && !store.isBusy }
    private var isRunningHere: Bool { store.runningPath == repository.path }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Git")
                .font(.headline)
            if repository.trust == .needsApproval {
                Label("Approve this repository first to run git actions.", systemImage: "lock.shield")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            GitOperationBannerView(repository: repository, store: store)
            buttons
            if isRunningHere, let title = store.runningTitle {
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                    Text("\(title) running")
                        .foregroundStyle(.secondary)
                }
            }
            GitReportView(path: repository.path, store: store, opener: opener)
            GitStashListView(repository: repository, store: store)
        }
        .task(id: repository) { await store.loadDetails(for: repository) }
    }

    private var buttons: some View {
        WrappingRow {
            GitActionMenuItems(repository: repository, store: store, style: .buttons)
        }
        .controlSize(.regular)
        .disabled(!isEnabled)
    }
}

enum GitActionMenuStyle {
    case buttons
    case menu
}

struct GitActionMenuItems: View {
    let repository: GitRepository
    let store: GitActionsStore
    let style: GitActionMenuStyle

    private var isEnabled: Bool { GitActionService.refusal(for: repository) == nil && !store.isBusy }
    private var hasUpstream: Bool { repository.aheadBehind != nil }
    private var isOperationInProgress: Bool { store.isOperationInProgress(in: repository) }

    var body: some View {
        Group {
            Button("Pull", systemImage: "arrow.down.circle") {
                Task { await store.run(.pull, in: repository) }
            }
            .disabled(isOperationInProgress)
            .tooltip("git pull --ff-only")
            Button("Pull (rebase)", systemImage: "arrow.triangle.pull") {
                Task { await store.run(.pullRebase, in: repository) }
            }
            .disabled(isOperationInProgress)
            .tooltip("git pull --rebase")
            Button(hasUpstream ? "Push…" : "Push to origin…", systemImage: "arrow.up.circle") {
                Task { await store.presentPush(for: repository) }
            }
            .disabled(repository.isDetached)
            .tooltip(hasUpstream ? "Push to the upstream" : "No upstream: push and set origin as upstream")
            Button("Stash…", systemImage: "tray.and.arrow.down") {
                store.presentStash(for: repository)
            }
            .disabled(isOperationInProgress)
            resetItems
        }
        .disabled(!isEnabled)
    }

    @ViewBuilder
    private var resetItems: some View {
        switch style {
        case .buttons:
            Menu("Reset", systemImage: "arrow.uturn.backward.circle") {
                resetButtons
            }
            .fixedSize()
        case .menu:
            resetButtons
        }
    }

    @ViewBuilder
    private var resetButtons: some View {
        Button("Reset soft…") { store.presentReset(for: repository, isHard: false) }
        Button("Reset hard…") { store.presentReset(for: repository, isHard: true) }
    }
}
