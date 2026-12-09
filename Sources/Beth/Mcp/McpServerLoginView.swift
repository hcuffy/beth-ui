import BethCore
import SwiftUI

struct McpServerLoginView: View {
    let account: CustomAccount
    let state: McpServerState
    let coordinator: McpLoginCoordinator
    @State private var isConfirmingLogOut = false

    private var accountName: String { ControlCharacterSanitizer.singleLine(account.name) }

    var body: some View {
        if coordinator.supportsLogin(account) {
            content
                .confirmationDialog("Log out of \(accountName)?", isPresented: $isConfirmingLogOut) {
                    Button("Log out", role: .destructive) { Task { await coordinator.logOut(accountId: account.id) } }
                    Button("Cancel", role: .cancel) {}
                } message: {
                    Text("Beth deletes the saved login from the Keychain. You can log in again later.")
                }
        }
    }

    @ViewBuilder
    private var content: some View {
        if coordinator.isRunning(accountId: account.id) {
            runningRow
        } else if isLoginNeeded {
            needsLoginRow
        } else if coordinator.isLoggedIn(accountId: account.id), isLoggedInState {
            loggedInRow
        }
    }

    private var isLoginNeeded: Bool {
        if case .needsLogin = state { return true }
        if case .failed = state { return coordinator.canRetryLogin(accountId: account.id) }
        return false
    }

    private var isLoggedInState: Bool {
        switch state {
        case .connected, .idle, .failed: true
        default: false
        }
    }

    private var runningRow: some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text("Waiting for the browser")
                .font(.callout)
                .foregroundStyle(.secondary)
            Spacer()
            Button("Cancel") { coordinator.cancel(accountId: account.id) }
                .controlSize(.small)
                .accessibilityLabel("Cancel the login for \(accountName)")
        }
    }

    private var needsLoginRow: some View {
        HStack(spacing: 8) {
            Text("This server needs a login.")
                .font(.callout)
                .foregroundStyle(.secondary)
            Spacer()
            Button("Log in") { Task { await coordinator.login(accountId: account.id) } }
                .controlSize(.small)
                .tooltip("Opens a login page at \(host)")
                .accessibilityLabel("Log in to \(accountName)")
                .accessibilityHint("Opens a login page at \(host)")
        }
    }

    private var loggedInRow: some View {
        HStack(spacing: 8) {
            Label("Logged in", systemImage: "person.crop.circle.badge.checkmark")
                .font(.callout)
                .foregroundStyle(.secondary)
            Spacer()
            Button("Log out") { isConfirmingLogOut = true }
                .controlSize(.small)
                .accessibilityLabel("Log out of \(accountName)")
        }
    }

    private var host: String {
        ControlCharacterSanitizer.singleLine(coordinator.loginHost(for: account))
    }
}
