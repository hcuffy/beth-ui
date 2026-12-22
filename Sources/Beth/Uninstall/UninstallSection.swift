import AppKit
import BethCore
import SwiftUI

struct UninstallSection: View {
    @State private var model = UninstallModel.live()

    var body: some View {
        Section {
            HStack {
                Label("Remove Beth and everything it added to this Mac.", systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Uninstall…", role: .destructive) {
                    Task { await model.begin() }
                }
                .disabled(model.phase != .idle)
                .tooltip("Shows what will be removed first, then asks before it does anything.")
            }
        } header: {
            Text("Uninstall")
                .foregroundStyle(.red)
        }
        .alert("A Claude session is still running. Continue?", isPresented: sessionWarningBinding) {
            Button("No", role: .cancel) { model.cancel() }
            Button("Yes", role: .destructive) { model.continueDespiteRunningSession() }
        } message: {
            Text("Beth's hooks are removed from Claude Code settings. A running session may report a missing hook until it restarts.")
        }
        .sheet(isPresented: confirmationBinding) {
            UninstallSheet(model: model)
        }
        .onChange(of: model.phase) { _, phase in
            guard case .finished(let report) = phase, report.failures.isEmpty else { return }
            AppLaunch.session.markCleanExit()
            exit(0)
        }
    }

    private var sessionWarningBinding: Binding<Bool> {
        Binding {
            model.phase == .sessionWarning
        } set: { isPresented in
            if !isPresented, model.phase == .sessionWarning { model.cancel() }
        }
    }

    private var confirmationBinding: Binding<Bool> {
        Binding {
            switch model.phase {
            case .confirming, .running, .finished: true
            case .idle, .checkingSessions, .sessionWarning: false
            }
        } set: { isPresented in
            if !isPresented, model.phase == .confirming { model.cancel() }
        }
    }
}
