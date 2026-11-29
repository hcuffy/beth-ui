import BethCore
import SwiftUI

struct ProtectedBranchesEditor: View {
    @Bindable var settings: AppSettings
    @State private var newBranch = ""
    @State private var message = ""

    var body: some View {
        Section("Protected branches") {
            Text("Beth refuses to push these branches and the remote's default branch. Open a pull request instead.")
                .font(.callout)
                .foregroundStyle(.secondary)
            ForEach(settings.protectedBranches, id: \.self) { branch in
                HStack {
                    Text(branch)
                        .font(.body.monospaced())
                    Spacer()
                    Button("Remove", systemImage: "minus.circle") { settings.removeProtectedBranch(branch) }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Remove \(branch)")
                }
            }
            HStack {
                TextField("Branch name", text: $newBranch)
                    .onSubmit { add() }
                Button("Add") { add() }
                    .disabled(newBranch.trimmingCharacters(in: .whitespaces).isEmpty)
                Button("Reset to defaults") {
                    settings.resetProtectedBranches()
                    message = ""
                }
            }
            if !message.isEmpty {
                Text(message)
                    .font(.callout)
                    .foregroundStyle(.red)
            }
        }
    }

    private func add() {
        if settings.addProtectedBranch(newBranch) {
            newBranch = ""
            message = ""
        } else {
            message = "Enter a valid branch name that is not in the list yet."
        }
    }
}
