import BethCore
import SwiftUI

struct StartTaskFormView: View {
    let model: StartTaskModel

    var body: some View {
        if let plan = model.plan {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    repositoryPicker(plan)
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
            Text(plan.isEnabled(.openClaude) ? "Prompt sent to Claude (\(plan.modelId))" : "Prompt (not sent, Open Claude is off)")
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
