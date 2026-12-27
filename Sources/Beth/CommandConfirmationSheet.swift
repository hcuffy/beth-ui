import SwiftUI

struct CommandConfirmationSheet: View {
    let line: String
    let reveal: () -> String
    let onRun: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Run this command?")
                .font(.headline)
            ScrollView {
                CommandLineText(line: line, reveal: reveal)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: 220)
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Run") {
                    dismiss()
                    onRun()
                }
            }
        }
        .padding(20)
        .frame(width: 520)
    }
}

struct CommandLineText: View {
    let line: String
    let reveal: () -> String
    @State private var revealed: String?

    private static let warningPrefix = "Warning: "

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array((revealed ?? line).split(separator: "\n").enumerated()), id: \.offset) { _, text in
                Text(verbatim: String(text))
                    .font(.system(.callout, design: .monospaced))
                    .foregroundStyle(text.hasPrefix(Self.warningPrefix) ? AnyShapeStyle(.orange) : AnyShapeStyle(.primary))
                    .textSelection(.enabled)
            }
            Toggle("Show hidden values", isOn: Binding(get: { revealed != nil }, set: { revealed = $0 ? reveal() : nil }))
                .toggleStyle(.checkbox)
        }
        .onChange(of: line) { revealed = nil }
    }
}
