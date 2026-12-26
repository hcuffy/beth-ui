import BethCore
import SwiftUI

struct McpWidgetSheet: View {
    let widgets: McpWidgetsStore
    let tool: McpToolDescriptor?
    let isNew: Bool
    @State private var draft: McpWidget
    @State private var errorMessage: String?
    @Environment(\.dismiss) private var dismiss

    init(widgets: McpWidgetsStore, tool: McpToolDescriptor?, draft: McpWidget, isNew: Bool) {
        self.widgets = widgets
        self.tool = tool
        self.isNew = isNew
        _draft = State(initialValue: draft)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(isNew ? "Pin as widget" : "Edit widget")
                .font(.headline)
            TextField("Title", text: $draft.title)
                .textFieldStyle(.roundedBorder)
            HStack(spacing: 16) {
                ForEach(McpWidgetPlacement.allCases, id: \.self) { placement in
                    Toggle(placement.title, isOn: placementBinding(placement))
                }
            }
            Picker("Refresh every", selection: $draft.refreshMinutes) {
                ForEach(McpWidget.refreshOptions, id: \.self) { minutes in
                    Text(minutes == 60 ? "1 hour" : "\(minutes) min").tag(minutes)
                }
            }
            .fixedSize()
            Toggle("Notify when the result changes", isOn: $draft.notifiesOnChange)
            Text("Stored arguments")
                .font(.subheadline.weight(.medium))
            ScrollView {
                Text(verbatim: ControlCharacterSanitizer.sanitized(JsonValue.object(draft.arguments).renderedText))
                    .font(.callout.monospaced())
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
            }
            .frame(minHeight: 60, maxHeight: 160)
            .background(.quaternary.opacity(0.4), in: .rect(cornerRadius: 6))
            if isNew {
                Text("Pinning allows Beth to run this tool with these arguments automatically.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            if let errorMessage {
                Text(verbatim: errorMessage).font(.callout).foregroundStyle(.red)
            }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(isNew ? "Pin" : "Save", action: save)
                    .keyboardShortcut(.defaultAction)
                    .disabled(draft.title.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(16)
        .frame(width: 420)
    }

    private func placementBinding(_ placement: McpWidgetPlacement) -> Binding<Bool> {
        Binding(
            get: { draft.placements.contains(placement) },
            set: { isOn in
                if isOn { draft.placements.insert(placement) } else { draft.placements.remove(placement) }
            })
    }

    private func save() {
        draft.title = ControlCharacterSanitizer.singleLine(draft.title)
        do {
            if isNew, let tool { try widgets.pin(draft, tool: tool) } else { try widgets.update(draft) }
            dismiss()
        } catch {
            errorMessage = error.message
        }
    }
}
