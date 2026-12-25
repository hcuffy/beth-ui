import BethCore
import SwiftUI

struct CustomAccountRowView: View {
    let account: CustomAccount
    let store: CustomAccountsStore
    let onEdit: () -> Void
    @State private var isConfirmingRemove = false
    @State private var pendingCommandLine: String?
    @State private var errorMessage: String?

    private var isMcp: Bool { account.kindLabel.hasPrefix("MCP") }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(account.name)
                    .font(.headline)
                Text(account.kindLabel)
                    .font(.caption)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(.quaternary, in: .capsule)
                Spacer()
                if isMcp {
                    Toggle("Enabled", isOn: enabledBinding)
                        .toggleStyle(.switch)
                        .controlSize(.small)
                }
            }
            if let result = store.testResults[account.id] {
                CustomTestResultView(result: result)
            } else {
                Text("Not tested")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            HStack {
                Button("Test") { requestTest() }
                    .disabled(store.testingIds.contains(account.id))
                if store.testingIds.contains(account.id) {
                    ProgressView().controlSize(.small)
                }
                Spacer()
                Button("Edit…", action: onEdit)
                Button("Remove…", role: .destructive) { isConfirmingRemove = true }
            }
            if let errorMessage {
                Text(errorMessage)
                    .font(.callout)
                    .foregroundStyle(.red)
            }
        }
        .confirmationDialog("Remove \(account.name)?", isPresented: $isConfirmingRemove) {
            Button("Remove and delete its Keychain items", role: .destructive) { remove() }
        } message: {
            Text("The saved tokens and secret values of this entry are deleted from the Keychain.")
        }
        .confirmationDialog("Run this command?", isPresented: commandConfirmation) {
            Button("Run") { confirmAndTest() }
        } message: {
            Text(pendingCommandLine ?? "")
        }
    }

    private var enabledBinding: Binding<Bool> {
        Binding {
            guard case .mcp(let config) = account.kind else { return false }
            return config.isEnabled
        } set: { newValue in
            do {
                try store.setEnabled(newValue, for: account.id)
                errorMessage = nil
            } catch {
                errorMessage = "Could not save the change (\(error))."
            }
        }
    }

    private var commandConfirmation: Binding<Bool> {
        Binding {
            pendingCommandLine != nil
        } set: { isPresented in
            if !isPresented { pendingCommandLine = nil }
        }
    }

    private func requestTest() {
        if let line = store.commandLineNeedingConfirmation(for: account) {
            pendingCommandLine = line
            return
        }
        Task { await store.test(id: account.id) }
    }

    private func confirmAndTest() {
        if pendingCommandLine != nil { store.confirmCommandLine(for: account) }
        pendingCommandLine = nil
        Task { await store.test(id: account.id) }
    }

    private func remove() {
        do {
            try store.remove(id: account.id)
            errorMessage = nil
        } catch {
            errorMessage = "Could not remove the entry (\(error))."
        }
    }
}
