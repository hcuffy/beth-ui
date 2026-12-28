import BethCore
import SwiftUI

struct CustomAccountEditSheet: View {
    let store: CustomAccountsStore
    let onClose: () -> Void
    @State private var draft: CustomAccountDraft
    @State private var isEditingExisting: Bool
    @State private var hasEdited = false
    @State private var isTesting = false
    @State private var testResult: CustomTestResult?
    @State private var pendingCommandLine: String?
    @State private var errorMessage: String?

    init(store: CustomAccountsStore, draft: CustomAccountDraft, onClose: @escaping () -> Void) {
        self.store = store
        self.onClose = onClose
        _draft = State(initialValue: draft)
        _isEditingExisting = State(initialValue: store.accounts.contains { $0.id == draft.id })
    }

    private var issues: [CustomDraftField: String] {
        hasEdited ? draft.issues : [:]
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    TextField("Name", text: $draft.name)
                    CustomFieldMessage(issues: issues, field: .name)
                    if !isEditingExisting && draft.kind != .service {
                        Picker("Transport", selection: $draft.kind) {
                            Text("stdio").tag(CustomDraftKind.mcpStdio)
                            Text("Streamable HTTP").tag(CustomDraftKind.mcpHttp)
                        }
                    }
                }
                switch draft.kind {
                case .service: CustomServiceFields(draft: $draft, issues: issues, hasStoredToken: draft.existingTokenReference != nil)
                case .mcpStdio: CustomMcpStdioFields(draft: $draft, issues: issues)
                case .mcpHttp: CustomMcpHttpFields(draft: $draft, issues: issues)
                }
                if !draft.secretWarnings.isEmpty {
                    Section {
                        Button("Store all flagged values in Keychain") { draft.storeAllInKeychain() }
                    }
                }
                if draft.kind != .service {
                    Section { Toggle("Enabled", isOn: $draft.isEnabled) }
                }
                Section {
                    HStack {
                        Button("Test connection") { requestTest() }
                            .disabled(!draft.isValid || isTesting)
                        if isTesting { ProgressView().controlSize(.small) }
                    }
                    if let testResult { CustomTestResultView(result: testResult) }
                }
            }
            .formStyle(.grouped)
            footer
        }
        .frame(width: 560, height: 560)
        .onChange(of: draft) { hasEdited = true }
        .sheet(isPresented: commandConfirmation) {
            CommandConfirmationSheet(line: pendingCommandLine ?? "", reveal: { revealedLine() }) { confirmAndTest() }
        }
    }

    private var footer: some View {
        HStack {
            if let errorMessage {
                Text(errorMessage)
                    .font(.callout)
                    .foregroundStyle(.red)
            }
            Spacer()
            Button("Cancel", role: .cancel, action: onClose)
                .keyboardShortcut(.cancelAction)
            Button("Save") { save() }
                .keyboardShortcut(.defaultAction)
                .disabled(!draft.isValid)
        }
        .padding(16)
    }

    private var commandConfirmation: Binding<Bool> {
        Binding {
            pendingCommandLine != nil
        } set: { isPresented in
            if !isPresented { pendingCommandLine = nil }
        }
    }

    private func save() {
        guard let submission = draft.build() else { return }
        do {
            try store.save(submission)
            onClose()
        } catch {
            errorMessage = Self.message(for: error)
        }
    }

    private static func message(for error: any Error) -> String {
        guard case CustomAccountsError.secretInPlainText(_, let field) = error else { return "Could not save (\(error))." }
        return "The \(field) looks like a secret. Store it in the Keychain."
    }

    private func revealedLine() -> String {
        guard let submission = draft.build() else { return "" }
        return store.revealedCommandLine(for: submission.account, pending: submission.secrets)
    }

    private func requestTest() {
        guard let submission = draft.build() else { return }
        if let line = store.commandLineNeedingConfirmation(for: submission.account) {
            pendingCommandLine = line
            return
        }
        runTest(submission)
    }

    private func confirmAndTest() {
        guard let submission = draft.build() else { return }
        if pendingCommandLine != nil { store.confirmCommandLine(for: submission.account) }
        pendingCommandLine = nil
        runTest(submission)
    }

    private func runTest(_ submission: CustomAccountSubmission) {
        isTesting = true
        testResult = nil
        Task {
            testResult = await store.runTest(submission)
            isTesting = false
        }
    }
}
