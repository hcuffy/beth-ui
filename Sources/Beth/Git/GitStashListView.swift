import BethCore
import SwiftUI

struct GitStashListView: View {
    let repository: GitRepository
    let store: GitActionsStore
    @State private var entryToDrop: StashEntry?

    private var entries: [StashEntry] {
        guard let details = store.details, details.path == repository.path else { return [] }
        return details.stashes
    }

    var body: some View {
        if !entries.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text("Stashes")
                    .font(.subheadline.weight(.semibold))
                ForEach(entries) { entry in
                    HStack {
                        Text("stash@{\(entry.index)}")
                            .font(.callout.monospaced())
                            .foregroundStyle(.secondary)
                        Text(entry.message)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Spacer()
                        Group {
                            Button("Apply") { Task { await store.run(.stashApply(index: entry.index), in: repository) } }
                            Button("Pop") { Task { await store.run(.stashPop(index: entry.index), in: repository) } }
                        }
                        .disabled(store.isOperationInProgress(in: repository))
                        Button("Drop", role: .destructive) { entryToDrop = entry }
                    }
                    .controlSize(.small)
                    .disabled(store.isBusy || GitActionService.refusal(for: repository) != nil)
                }
            }
            .confirmationDialog(
                "Drop this stash?",
                isPresented: Binding(get: { entryToDrop != nil }, set: { if !$0 { entryToDrop = nil } }),
                presenting: entryToDrop
            ) { entry in
                Button("Drop stash@{\(entry.index)}", role: .destructive) {
                    Task { await store.run(.stashDrop(index: entry.index), in: repository) }
                }
            } message: { entry in
                Text("\"\(entry.message)\" will be deleted and cannot be restored easily.")
            }
        }
    }
}
