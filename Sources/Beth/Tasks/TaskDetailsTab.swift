import BethCore
import SwiftUI

struct TaskDetailsTab: View {
    let item: WorkItem
    @Bindable var editor: TaskEditorModel
    @State private var isConfirmingSave = false

    private static let bodyLimit = 20000

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Description")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                if item.isEditable, editor.descriptionDraft == nil {
                    Button("Edit") { editor.beginEditingDescription() }
                        .disabled(editor.details == nil || editor.isWorking)
                        .tooltip("Edit the description on \(item.source.displayName)")
                }
            }
            if editor.descriptionDraft == nil {
                readOnly
            } else {
                editing
            }
        }
    }

    private var readOnly: some View {
        let text = String(ControlCharacterSanitizer.sanitized(editor.details?.description ?? item.body).prefix(Self.bodyLimit))
        return Text(verbatim: text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "No description." : text)
            .textSelection(.enabled)
    }

    private var editing: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextEditor(text: Binding(get: { editor.descriptionDraft ?? "" }, set: { editor.descriptionDraft = $0 }))
                .font(.body.monospaced())
                .frame(minHeight: 220)
                .border(.quaternary)
            HStack {
                Button("Save…") { isConfirmingSave = true }
                    .disabled(editor.isWorking)
                Button("Cancel") { editor.descriptionDraft = nil }
            }
        }
        .confirmationDialog("Replace the description on \(item.source.displayName)?", isPresented: $isConfirmingSave) {
            Button("Replace description") { Task { await editor.saveDescription() } }
        } message: {
            Text("Everyone who can see \(item.identifier) sees the new text.")
        }
    }
}

struct TaskStatusMenu: View {
    let item: WorkItem
    let editor: TaskEditorModel
    @State private var chosen: TaskStatusOption?

    var body: some View {
        Menu("Change status") {
            ForEach(editor.details?.statusOptions ?? []) { option in
                Button(option.title) { chosen = option }
            }
        }
        .fixedSize()
        .disabled(editor.isWorking || editor.details?.statusOptions.isEmpty != false)
        .tooltip("Change the status on \(item.source.displayName)")
        .confirmationDialog(
            "\(chosen?.title ?? "") for \(item.identifier)?", isPresented: Binding(get: { chosen != nil }, set: { if !$0 { chosen = nil } }),
            presenting: chosen
        ) { option in
            Button(option.title) { Task { await editor.setStatus(option) } }
        } message: { _ in
            Text("This changes the item on \(item.source.displayName). A closed or finished task leaves your list.")
        }
    }
}
