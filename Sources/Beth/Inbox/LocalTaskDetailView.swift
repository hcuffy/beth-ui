import BethCore
import SwiftUI

struct LocalTaskDetailView: View {
    let task: LocalTask
    let onDone: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(verbatim: ControlCharacterSanitizer.singleLine(task.title))
                    .font(.title2.bold())
                    .textSelection(.enabled)
                if let note = task.note {
                    Text(verbatim: note)
                        .textSelection(.enabled)
                }
                Divider()
                LabeledContent("Created") { Text(task.createdAt, format: .dateTime.day().month().year().hour().minute()) }
                LabeledContent("Origin") { Text(verbatim: task.origin.title) }
                Button("Done", action: onDone)
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationTitle("Task")
    }
}
