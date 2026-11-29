import BethCore
import SwiftUI

struct PluginActionSheet: View {
    let services: PluginsServices
    let plan: PluginCommandPlan
    @State private var hasStarted = false
    @Environment(\.dismiss) private var dismiss

    private var store: PluginsStore { services.store }

    private var result: PluginActionResult? {
        guard hasStarted, store.lastResult?.plan == plan else { return nil }
        return store.lastResult
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.title3.weight(.semibold))
            if plan.action == .install { warning("Plugins can run code on your Mac (hooks and MCP servers). Install only plugins you trust.") }
            if plan.action == .uninstall { warning("This removes the plugin from this Claude config folder.") }
            Text("Claude config folder: \(services.configLabel(for: plan.config.path))")
                .font(.callout)
                .foregroundStyle(.secondary)
            Text("Command")
                .font(.subheadline.weight(.medium))
            codeBox(plan.preview)
            outputSection
            buttons
        }
        .padding(20)
        .frame(width: 540)
        .task {
            guard plan.action == .details else { return }
            await start()
        }
    }

    @ViewBuilder
    private var outputSection: some View {
        if store.isRunning && hasStarted {
            ProgressView("Running")
        } else if let result {
            Label(result.isSuccess ? "Done" : "The command failed", systemImage: result.isSuccess ? "checkmark.circle.fill" : "xmark.octagon.fill")
                .foregroundStyle(result.isSuccess ? .green : .red)
            ScrollView {
                codeBox(result.output.isEmpty ? "No output." : result.output)
            }
            .frame(minHeight: 80, maxHeight: 280)
        }
    }

    private var buttons: some View {
        HStack {
            Spacer()
            if result == nil && plan.action != .details {
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(runTitle, role: isDestructive ? .destructive : nil) { Task { await start() } }
                    .keyboardShortcut(.defaultAction)
                    .disabled(store.isRunning)
            } else {
                Button("Close") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
        }
    }

    private var isDestructive: Bool { plan.action == .uninstall }

    private var runTitle: String {
        switch plan.action {
        case .install: "Install"
        case .uninstall: "Uninstall"
        case .configure: "Show options"
        default: plan.action.rawValue.capitalized
        }
    }

    private var title: String {
        let name = ControlCharacterSanitizer.singleLine(plan.pluginId)
        return plan.action == .details ? "Details for \(name)" : "\(runTitle) \(name)?"
    }

    private func start() async {
        hasStarted = true
        if plan.action == .details { await store.details(pluginId: plan.pluginId, config: plan.config) } else { await store.perform(plan) }
    }

    private func warning(_ text: String) -> some View {
        Label(text, systemImage: "exclamationmark.triangle.fill")
            .foregroundStyle(.orange)
    }

    private func codeBox(_ text: String) -> some View {
        Text(verbatim: ControlCharacterSanitizer.sanitized(text))
            .font(.callout.monospaced())
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(8)
            .background(.quaternary.opacity(0.4), in: .rect(cornerRadius: 6))
    }
}
