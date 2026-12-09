import BethCore
import SwiftUI

struct TaskCommentsView: View {
    let item: WorkItem
    @Bindable var editor: TaskEditorModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let comments = editor.details?.comments {
                if comments.isEmpty {
                    Text("No comments yet.").foregroundStyle(.secondary)
                }
                ForEach(comments) { comment in
                    row(comment)
                }
            }
            Text("New comment")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            TextEditor(text: $editor.commentDraft)
                .frame(minHeight: 90)
                .border(.quaternary)
                .accessibilityLabel("New comment")
            Button("Post comment") { Task { await editor.postComment() } }
                .disabled(!editor.canPostComment)
                .tooltip("Post on \(item.source.displayName). Others can see it.")
        }
    }

    private func row(_ comment: TaskComment) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text(verbatim: ControlCharacterSanitizer.singleLine(comment.author))
                    .font(.callout.weight(.semibold))
                if comment.createdAt != .distantPast {
                    Text(comment.createdAt, format: .relative(presentation: .named))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Text(verbatim: ControlCharacterSanitizer.sanitized(comment.body))
                .textSelection(.enabled)
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.4), in: .rect(cornerRadius: 8))
    }
}
