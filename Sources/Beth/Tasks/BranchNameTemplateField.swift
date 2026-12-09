import BethCore
import SwiftUI

struct BranchNameTemplateField: View {
    @Bindable var git: GitPreferences

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                TextField("Branch name template", text: $git.branchNameTemplate, prompt: Text(verbatim: BranchNameTemplate.defaultValue))
                    .textFieldStyle(.roundedBorder)
                    .font(.body.monospaced())
                    .tooltip("Placeholders: {type} is feature or fix, {id} is the issue number, {slug} is the title in lowercase words.")
                Button("Reset") {
                    git.resetBranchNameTemplate()
                }
                .disabled(git.branchNameTemplate == BranchNameTemplate.defaultValue)
                .tooltip("Go back to \(BranchNameTemplate.defaultValue)")
            }
            if let problem = git.branchNameTemplateProblem {
                Label(problem.message, systemImage: "exclamationmark.triangle")
                    .font(.callout)
                    .foregroundStyle(.red)
            } else if let example = git.branchNameExample {
                Text("Example: \(example)")
                    .font(.callout.monospaced())
                    .foregroundStyle(.secondary)
            }
        }
    }
}
