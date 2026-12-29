import BethCore
import SwiftUI

struct GitSheetHost: View {
    let sheet: GitSheet
    let store: GitActionsStore
    let repositories: [GitRepository]

    var body: some View {
        switch sheet {
        case .abort(let request):
            if let repository = repository(at: request.path) {
                AbortConfirmSheet(request: request, repository: repository, store: store)
            }
        case .push(let preview):
            if let repository = repository(at: preview.path) {
                PushConfirmSheet(preview: preview, repository: repository, store: store)
            }
        case .reset(let request):
            if let repository = repository(at: request.path) {
                ResetConfirmSheet(
                    model: GitResetModel(request: request, queries: store.queries, service: store.service), repository: repository, store: store)
            }
        case .stash(let path):
            if let repository = repository(at: path) {
                StashSheet(repository: repository, store: store)
            }
        }
    }

    private func repository(at path: String) -> GitRepository? {
        repositories.first { $0.path == path }
    }
}

struct PushConfirmSheet: View {
    let preview: PushPreview
    let repository: GitRepository
    let store: GitActionsStore

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Push \(preview.target.source) to \(preview.destination)")
                .font(.title3.weight(.semibold))
            if preview.commits.isEmpty {
                Text("There are no new commits to push to \(preview.destination).")
            } else {
                Text("\(CountPhrase.commits(preview.aheadCount)) will be pushed to \(preview.destination):")
                CommitListView(commits: preview.commits)
            }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { store.sheet = nil }
                    .keyboardShortcut(.cancelAction)
                Button("Push") {
                    store.sheet = nil
                    Task { await store.confirmPush(preview, in: repository) }
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 480)
    }
}

struct StashSheet: View {
    let repository: GitRepository
    let store: GitActionsStore
    @State private var request = StashRequest()

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Stash changes")
                .font(.title3.weight(.semibold))
            TextField("Message (optional)", text: $request.message)
                .textFieldStyle(.roundedBorder)
            Toggle("Include untracked files", isOn: $request.includesUntracked)
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { store.sheet = nil }
                    .keyboardShortcut(.cancelAction)
                Button("Stash") {
                    store.sheet = nil
                    Task { await store.run(.stash(request), in: repository) }
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 400)
    }
}

struct CommitListView: View {
    let commits: [CommitSummary]

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 2) {
                ForEach(commits) { commit in
                    Text(commit.display)
                        .font(.callout.monospaced())
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(8)
        }
        .frame(maxHeight: 160)
        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 6))
    }
}
