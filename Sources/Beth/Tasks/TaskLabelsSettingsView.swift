import BethCore
import SwiftUI

struct TaskLabelsSettingsView: View {
    @Bindable var settings: TaskSettings
    @State private var newName = ""
    @State private var isConfirmingRestore = false

    var body: some View {
        Form {
            Section("Task assistant") {
                Toggle("Show the Ask Claude tab on tasks", isOn: $settings.isAssistantEnabled)
                Text("Each question shows what is sent and waits for your confirmation.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Section {
                ForEach($settings.labelRules) { $rule in
                    TaskLabelRuleRow(rule: $rule, settings: settings)
                }
            } header: {
                Text("Labels")
            } footer: {
                Text(
                    "A task matches a label by its name or one of the other names, for example “priority::high” matches High. The top label sorts first. Turn on Alert to be notified when a task gets that label."
                )
            }
            Section {
                HStack {
                    TextField("New label", text: $newName)
                        .onSubmit(add)
                    Button("Add", action: add)
                        .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                Button("Restore default labels") { isConfirmingRestore = true }
                    .tooltip("Replaces your label list with Beth's default list")
                    .confirmationDialog("Restore default labels?", isPresented: $isConfirmingRestore) {
                        Button("Restore", role: .destructive) { settings.resetRules() }
                    } message: {
                        Text("This replaces your whole label list, including colors, order and alerts.")
                    }
            }
        }
        .formStyle(.grouped)
    }

    private func add() {
        if settings.addRule(named: newName) { newName = "" }
    }
}
