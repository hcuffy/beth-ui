import BethCore
import SwiftUI

struct McpToolFormView: View {
    let fields: [McpFormField]
    @Binding var values: [String: String]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(fields) { field in
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: ControlCharacterSanitizer.singleLine(field.title) + (field.isRequired ? " *" : ""))
                        .font(.subheadline.weight(.medium))
                        .accessibilityLabel(field.isRequired ? "\(field.title), required" : field.title)
                    control(for: field)
                    if let description = field.description, !description.isEmpty {
                        Text(verbatim: ControlCharacterSanitizer.sanitized(description))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private func binding(_ field: McpFormField) -> Binding<String> {
        Binding(get: { values[field.name] ?? "" }, set: { values[field.name] = $0 })
    }

    @ViewBuilder
    private func control(for field: McpFormField) -> some View {
        switch field.kind {
        case .text:
            TextField(field.title, text: binding(field))
                .textFieldStyle(.roundedBorder)
                .labelsHidden()
        case .number, .integer:
            TextField(field.title, text: binding(field), prompt: Text(field.kind == .integer ? "Whole number" : "Number"))
                .textFieldStyle(.roundedBorder)
                .labelsHidden()
        case .choice(let options):
            Picker(field.title, selection: binding(field)) {
                if !field.isRequired { Text("Not set").tag("") }
                ForEach(options, id: \.self) { option in
                    Text(verbatim: ControlCharacterSanitizer.singleLine(option)).tag(option)
                }
            }
            .labelsHidden()
            .fixedSize()
        case .boolean:
            Picker(field.title, selection: binding(field)) {
                if !field.isRequired { Text("Not set").tag("") }
                Text("True").tag("true")
                Text("False").tag("false")
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
        case .textList:
            editor(field, prompt: "One entry per line")
        case .json:
            editor(field, prompt: "JSON")
        }
    }

    private func editor(_ field: McpFormField, prompt: String) -> some View {
        TextEditor(text: binding(field))
            .font(.body.monospaced())
            .frame(minHeight: 70, maxHeight: 160)
            .scrollContentBackground(.hidden)
            .padding(4)
            .background(.quaternary.opacity(0.4), in: .rect(cornerRadius: 6))
            .accessibilityLabel("\(field.title), \(prompt)")
    }
}
