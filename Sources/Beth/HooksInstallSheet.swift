import BethCore
import SwiftUI

struct HooksInstallSheet: View {
    let preview: HooksPreview
    let onCancel: () -> Void
    let onConfirm: () -> Void

    private var isInstall: Bool { preview.plan.action == .install }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(isInstall ? "Install Beth hooks" : "Remove Beth hooks")
                .font(.title3.weight(.semibold))
            Text("Beth will change \(preview.targetDescription). Existing settings and hooks stay as they are.")
            if let backup = preview.backupPath {
                Text("A backup is saved first: \(backup)")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            } else {
                Text("The file does not exist yet, so there is nothing to back up.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            ScrollView([.vertical, .horizontal]) {
                Text(preview.plan.diff)
                    .font(.caption.monospaced())
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
            }
            .frame(height: 260)
            .background(.quaternary.opacity(0.4), in: .rect(cornerRadius: 6))
            HStack {
                Spacer()
                Button("Cancel", role: .cancel, action: onCancel)
                    .keyboardShortcut(.cancelAction)
                Button(isInstall ? "Install" : "Remove", action: onConfirm)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!preview.plan.changesAnything)
            }
        }
        .padding(20)
        .frame(width: 520)
    }
}
