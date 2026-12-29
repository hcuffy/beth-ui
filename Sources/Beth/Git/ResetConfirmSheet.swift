import BethCore
import SwiftUI

struct ResetConfirmSheet: View {
    @State var model: GitResetModel
    let repository: GitRepository
    let store: GitActionsStore

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(model.isHard ? "Reset hard" : "Reset soft")
                .font(.title3.weight(.semibold))
            LabeledContent("Repository", value: repository.name)
            if let snapshot = model.snapshot {
                LabeledContent("Branch", value: snapshot.branch ?? "Detached HEAD")
            }
            if let problem = model.problem {
                Label(problem, systemImage: "lock.fill")
                    .foregroundStyle(.orange)
            }
            Picker("Reset to", selection: $model.target) {
                ForEach(model.commits) { commit in
                    Text(commit.display).tag(commit.hash)
                }
            }
            if model.problem != nil {
                EmptyView()
            } else if model.isHard {
                hardWarning
            } else {
                Text(
                    "Changes from \(CountPhrase.commits(model.impact.leavingCommits.count)) after the target are kept as staged changes. Nothing is lost."
                )
                if !model.impact.leavingCommits.isEmpty {
                    CommitListView(commits: model.impact.leavingCommits)
                }
            }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { store.sheet = nil }
                    .keyboardShortcut(.cancelAction)
                Button("Reset") {
                    store.sheet = nil
                    Task { await store.confirmReset(model, in: repository) }
                }
                .buttonStyle(.borderedProminent)
                .tint(model.isHard ? .red : .accentColor)
                .disabled(!model.canReset)
            }
        }
        .padding(20)
        .frame(width: 520)
        .task { await model.load() }
    }

    @ViewBuilder
    private var hardWarning: some View {
        Label("This cannot be undone.", systemImage: "exclamationmark.triangle.fill")
            .foregroundStyle(.red)
        if model.impact.uncommittedFiles.isEmpty {
            Text("No uncommitted changes to tracked files will be lost.")
        } else {
            Text("Uncommitted changes in these files will be lost:")
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(model.impact.uncommittedFiles, id: \.self) { file in
                        Text(file)
                            .font(.callout.monospaced())
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(8)
            }
            .frame(maxHeight: 120)
            .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 6))
        }
        if !model.impact.leavingCommits.isEmpty {
            Text("These commits leave the branch:")
            CommitListView(commits: model.impact.leavingCommits)
        }
    }
}
