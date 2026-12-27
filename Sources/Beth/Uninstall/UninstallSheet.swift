import BethCore
import SwiftUI

struct UninstallSheet: View {
    @Bindable var model: UninstallModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            switch model.phase {
            case .finished(let report):
                UninstallFailureView(report: report)
            default:
                confirmation
            }
        }
        .padding(20)
        .frame(width: 540)
    }

    private var confirmation: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Are you sure?")
                .font(.title3.weight(.semibold))
            Text("Beth removes the checked items, moves itself to the Trash and quits. Unchecked items stay. This cannot be undone.")
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(model.items) { item in
                        Toggle(isOn: selectionBinding(for: item.kind)) {
                            UninstallItemLabel(item: item)
                        }
                        .toggleStyle(.checkbox)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 320)
            Text(
                "Kept: Beth's tokens in the Keychain, every .beth-backup- copy, and your shell profile. If you added Beth's folder to PATH in ~/.zprofile, remove that line yourself."
            )
            .font(.callout)
            .foregroundStyle(.secondary)
            HStack {
                if model.phase == .running { ProgressView().controlSize(.small) }
                Spacer()
                Button("Cancel", role: .cancel) { model.cancel() }
                    .keyboardShortcut(.cancelAction)
                    .disabled(model.phase == .running)
                Button("Uninstall", role: .destructive) {
                    Task { await model.confirm() }
                }
                .disabled(model.phase == .running)
            }
        }
    }

    private func selectionBinding(for kind: UninstallItemKind) -> Binding<Bool> {
        Binding {
            model.isSelected(kind)
        } set: { isSelected in
            model.setSelected(kind, to: isSelected)
        }
    }
}

private struct UninstallItemLabel: View {
    let item: UninstallItem

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(item.title)
            Text(item.detail)
                .font(.caption)
                .foregroundStyle(.secondary)
            ForEach(item.paths, id: \.self) { path in
                Text(path)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
        }
    }
}

private struct UninstallFailureView: View {
    let report: UninstallReport

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Some items could not be removed")
                .font(.title3.weight(.semibold))
            if report.isStopped {
                Text("Beth stopped here. Nothing else was removed and Beth stays installed.")
            }
            ForEach(Array(report.failures.enumerated()), id: \.offset) { _, failure in
                VStack(alignment: .leading, spacing: 2) {
                    Text(failure.title)
                    Text(failure.message)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            }
            HStack {
                Spacer()
                Button("Quit Beth") {
                    AppLaunch.session.markCleanExit()
                    exit(0)
                }
                .keyboardShortcut(.defaultAction)
            }
        }
    }
}
