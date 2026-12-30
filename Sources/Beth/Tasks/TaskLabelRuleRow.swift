import BethCore
import SwiftUI

struct TaskLabelRuleRow: View {
    @Binding var rule: LabelRule
    let settings: TaskSettings
    @State private var aliasText = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Circle()
                    .fill(rule.color.swiftUIColor)
                    .frame(width: 10, height: 10)
                    .accessibilityHidden(true)
                Text(verbatim: rule.name)
                    .font(.headline)
                Spacer()
                Picker("Color", selection: $rule.color) {
                    ForEach(LabelColor.allCases, id: \.self) { color in
                        Text(color.title).tag(color)
                    }
                }
                .labelsHidden()
                .fixedSize()
                Toggle("Alert", isOn: $rule.notifies)
                    .toggleStyle(.checkbox)
                    .tooltip("Notify me when a task gets this label")
                    .onChange(of: rule.notifies) { _, isOn in
                        guard isOn else { return }
                        Task { _ = await NotificationService.shared.requestAuthorization() }
                    }
                iconButton("Move up", symbol: "chevron.up") { settings.moveRule(id: rule.id, offset: -1) }
                    .disabled(settings.labelRules.first?.id == rule.id)
                iconButton("Move down", symbol: "chevron.down") { settings.moveRule(id: rule.id, offset: 1) }
                    .disabled(settings.labelRules.last?.id == rule.id)
                iconButton("Remove label", symbol: "trash") { settings.removeRule(id: rule.id) }
            }
            TextField("Other names, separated by commas", text: $aliasText)
                .textFieldStyle(.roundedBorder)
                .labelsHidden()
                .onChange(of: aliasText) { _, text in
                    let aliases = Self.aliases(in: text)
                    if aliases != rule.aliases { rule.aliases = aliases }
                }
        }
        .onAppear { aliasText = rule.aliases.joined(separator: ", ") }
        .onChange(of: rule.aliases) { _, aliases in
            if aliases != Self.aliases(in: aliasText) { aliasText = aliases.joined(separator: ", ") }
        }
    }

    private static func aliases(in text: String) -> [String] {
        text.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    private func iconButton(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
        }
        .buttonStyle(.borderless)
        .tooltip(title)
        .accessibilityLabel(title)
    }
}
