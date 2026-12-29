import BethCore
import SwiftUI

struct GitOperationBannerView: View {
    let repository: GitRepository
    let store: GitActionsStore
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        if let details = store.details, details.path == repository.path, let operation = details.operation {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    Label("\(operation.title) in progress", systemImage: "exclamationmark.arrow.triangle.2.circlepath")
                        .font(.callout.weight(.semibold))
                    Spacer()
                    Button("Continue") { Task { await store.run(.continueOperation(operation), in: repository) } }
                        .disabled(!details.unmerged.isEmpty || store.isBusy)
                        .tooltip(details.unmerged.isEmpty ? "Continue \(operation.commandName)" : "Resolve the conflicts first")
                    Button("Abort", role: .destructive) { store.presentAbort(operation, for: repository) }
                        .disabled(store.isBusy)
                }
                if !details.unmerged.isEmpty {
                    ForEach(details.unmerged) { file in
                        HStack {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(.red)
                            Text(file.path)
                                .font(.callout.monospaced())
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Spacer()
                            Button("Resolve…") {
                                store.requestConflicts(for: repository)
                                openWindow(value: ConflictWindowRequest(repositoryPath: repository.path))
                            }
                            .controlSize(.small)
                        }
                    }
                }
            }
            .padding(10)
            .background(Color.orange.opacity(0.15), in: .rect(cornerRadius: 8))
        }
    }
}

struct ConflictWindowRequest: Codable, Hashable {
    let repositoryPath: String
}
