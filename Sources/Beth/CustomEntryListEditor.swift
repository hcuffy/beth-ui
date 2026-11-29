import BethCore
import SwiftUI

struct CustomEntryListEditor: View {
    let title: String
    let nameLabel: String
    @Binding var entries: [CustomDraftEntry]
    let issues: [CustomDraftField: String]
    var warnings: [CustomDraftField: String] = [:]
    var showsName = true

    var body: some View {
        Section(title) {
            ForEach($entries) { $entry in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        if showsName {
                            TextField(nameLabel, text: $entry.name)
                                .textFieldStyle(.roundedBorder)
                                .autocorrectionDisabled()
                        }
                        valueField(for: $entry)
                        Toggle("Secret", isOn: $entry.isSecret)
                            .toggleStyle(.checkbox)
                        Button("Remove", systemImage: "minus.circle") {
                            entries.removeAll { $0.id == entry.id }
                        }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                    }
                    if let message = issues[.entry(entry.id)] {
                        Text(message)
                            .font(.callout)
                            .foregroundStyle(.red)
                    }
                    if let warning = warnings[.entry(entry.id)], !entry.isSecret {
                        HStack {
                            Text(warning)
                                .font(.callout)
                                .foregroundStyle(.orange)
                            Button("Store in Keychain") { entry.isSecret = true }
                                .controlSize(.small)
                        }
                    }
                }
            }
            Button("Add \(nameLabel.lowercased())", systemImage: "plus") {
                entries.append(CustomDraftEntry())
            }
            .buttonStyle(.borderless)
        }
    }

    @ViewBuilder
    private func valueField(for entry: Binding<CustomDraftEntry>) -> some View {
        if entry.wrappedValue.isSecret {
            SecureField(entry.wrappedValue.existingReference == nil ? "Value" : "Saved, leave empty to keep", text: entry.value)
                .textFieldStyle(.roundedBorder)
        } else {
            TextField("Value", text: entry.value)
                .textFieldStyle(.roundedBorder)
                .autocorrectionDisabled()
        }
    }
}
