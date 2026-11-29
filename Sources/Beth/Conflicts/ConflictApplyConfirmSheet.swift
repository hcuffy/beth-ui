import BethCore
import SwiftUI

struct ConflictApplyConfirmSheet: View {
    let model: ConflictResolverModel
    let warning: String
    @Binding var isPresented: Bool
    @State private var skipsFutureConfirmation = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Apply result")
                .font(.title3.weight(.semibold))
            Text(model.applyConfirmationText)
                .textSelection(.enabled)
            if !warning.isEmpty {
                Label(warning, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .font(.callout)
            }
            Toggle("Don't ask again for this file in this session", isOn: $skipsFutureConfirmation)
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { isPresented = false }
                    .keyboardShortcut(.cancelAction)
                Button("Apply") {
                    if skipsFutureConfirmation, let path = model.selectedPath {
                        model.skipApplyConfirmation(for: path)
                    }
                    isPresented = false
                    Task { await model.applyCurrentFile() }
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 460)
    }
}
