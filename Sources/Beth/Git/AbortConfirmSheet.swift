import BethCore
import SwiftUI

struct AbortConfirmSheet: View {
    let request: GitAbortRequest
    let repository: GitRepository
    let store: GitActionsStore

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(request.title)
                .font(.title3.weight(.semibold))
            LabeledContent("Repository", value: repository.name)
            Label(request.warning, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.red)
            HStack {
                Spacer()
                Button("Abort \(request.operation.commandName)", role: .destructive) {
                    store.sheet = nil
                    Task { await store.confirmAbort(request, in: repository) }
                }
                Button("Cancel", role: .cancel) { store.sheet = nil }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 460)
        .background {
            Button("Cancel") { store.sheet = nil }
                .keyboardShortcut(.cancelAction)
                .opacity(0)
                .accessibilityHidden(true)
        }
    }
}
