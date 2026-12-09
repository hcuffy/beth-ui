import BethCore
import SwiftUI

struct StartTaskFormView: View {
    let model: StartTaskModel

    var body: some View {
        if let plan = model.plan {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    repositoryPicker(plan)
                    remoteProblemNotice
                    branchSection(plan)
                    stepsSection(plan)
                    promptSection(plan)
                    blockers(plan)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func repositoryPicker(_ plan: StartTaskPlan) -> some View {
        Picker("Repository", selection: repositoryBinding) {
            if plan.repository == nil {
                Text("Choose a repository").tag(String?.none)
            }
            if !plan.suggestedRepositories.isEmpty {
                Section("Suggested") {
                    ForEach(plan.suggestedRepositories) { repository in
                        Text(verbatim: repository.name).tag(Optional(repository.path))
                    }
                }
            }
            Section("All repositories") {
                ForEach(model.otherRepositories) { repository in
                    Text(verbatim: repository.name).tag(Optional(repository.path))
                }
            }
        }
    }

    private func branchSection(_ plan: StartTaskPlan) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            TextField("Branch", text: branchBinding)
                .textFieldStyle(.roundedBorder)
                .font(.callout.monospaced())
            Toggle("Use a worktree", isOn: worktreeBinding)
            if plan.useWorktree, let path = plan.worktreePath {
                Text(verbatim: path)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
        }
    }

    private func stepsSection(_ plan: StartTaskPlan) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Steps")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            ForEach(plan.steps) { stepPlan in
                VStack(alignment: .leading, spacing: 2) {
                    Toggle(stepPlan.step.title, isOn: stepBinding(stepPlan.step))
                    Text(verbatim: model.stepDescription(stepPlan.step))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                        .padding(.leading, 20)
                }
            }
        }
    }

    private func promptSection(_ plan: StartTaskPlan) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(
                plan.isEnabled(.openClaude)
                    ? "Prompt sent to Claude (\(ClaudeModel.launchLabel(for: plan.modelId)))" : "Prompt (not sent, Open Claude is off)"
            )
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.secondary)
            ScrollView {
                Text(verbatim: plan.prompt)
                    .font(.caption.monospaced())
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
            }
            .frame(height: 170)
            .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 8))
        }
    }

    @ViewBuilder
    private var remoteProblemNotice: some View {
        if let problem = model.remoteProblem, model.isBlockedByRemote {
            VStack(alignment: .leading, spacing: 2) {
                Label(Self.remoteProblemTitle(problem), systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.red)
                Text(Self.remoteProblemHint(problem))
                    .foregroundStyle(.secondary)
                    .padding(.leading, 20)
            }
            .font(.callout)
        }
    }

    private static func remoteProblemTitle(_ problem: GitRemoteError) -> String {
        switch problem {
        case .noRemote: "This repository has no remote."
        case .ambiguousRemote(let names): "This repository has more than one remote (\(names.joined(separator: ", ")))."
        case .defaultBranchUnknown(let remote): "The default branch of \(remote) could not be found."
        }
    }

    private static func remoteProblemHint(_ problem: GitRemoteError) -> String {
        switch problem {
        case .noRemote: "Add one with git remote add, then reopen this window."
        case .ambiguousRemote: "Set an upstream for the current branch with git branch --set-upstream-to, then reopen this window."
        case .defaultBranchUnknown: "Run git fetch in the repository, then reopen this window."
        }
    }

    private func blockers(_ plan: StartTaskPlan) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(Array(plan.blockers.enumerated()), id: \.offset) { entry in
                Label(entry.element.message, systemImage: "exclamationmark.triangle.fill")
                    .font(.callout)
                    .foregroundStyle(.red)
            }
        }
    }

    private var repositoryBinding: Binding<String?> {
        Binding {
            model.plan?.repository?.path
        } set: { path in
            Task { await model.selectRepository(path: path) }
        }
    }

    private var branchBinding: Binding<String> {
        Binding {
            model.plan?.branchName ?? ""
        } set: { name in
            model.setBranchName(name)
        }
    }

    private var worktreeBinding: Binding<Bool> {
        Binding {
            model.plan?.useWorktree ?? false
        } set: { isOn in
            model.setUsesWorktree(isOn)
        }
    }

    private func stepBinding(_ step: StartTaskStep) -> Binding<Bool> {
        Binding {
            model.plan?.isEnabled(step) ?? false
        } set: { isOn in
            model.setEnabled(isOn, for: step)
        }
    }
}
